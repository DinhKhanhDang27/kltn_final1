#!/usr/bin/env python3
"""boot_tool — phía PC của giao thức nạp ảnh qua UART (BLK-BOOT-001, mục "Giao thức nạp UART", D81).

Luồng: chờ byte 'C' của board -> gửi header 24 byte (magic, load_addr, entry, length, image_crc32, header_crc32)
-> nhận ACK/CAN -> gửi từng khối (STX, seq, len, dữ liệu, CRC32) chờ ACK/NAK -> gửi END -> nhận ACK + "GO"
(ảnh đúng, board nhảy tới entry) hoặc CAN + mã lỗi. Hằng số: boot_proto.py (sinh từ fw/common/boot_proto.yml).

Lõi (BootClient) chạy trên một đối tượng byte-stream trừu tượng, không cần cổng thật:
    write(data: bytes) -> None
    read(size: int, timeout: float) -> bytes     # đủ size byte, hoặc ít hơn (có thể rỗng) khi hết timeout (giây)
Thời gian chờ chỉ tính qua đối số timeout của read, nên chạy được trên luồng giả có thời gian ảo (test).

Dùng với board thật (cần pyserial: pip install pyserial):
    boot_tool.py load build/fw/selftest.elf --port /dev/ttyUSB0
    boot_tool.py load app.bin --addr 0x10000000 --entry 0x10000080 --port /dev/ttyUSB0 --monitor 5

Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import argparse
import struct
import sys
import zlib
from pathlib import Path
from typing import Callable, Protocol

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent.parent / "util"))

import boot_proto as bp  # noqa: E402  (sinh bởi util/bootprotogen.py)

# Địa chỉ nạp mặc định cho file .bin: đầu SRAM (docs/system/soc_spec.md, bản đồ địa chỉ); entry = +0x80 (crt0).
DEFAULT_LOAD_ADDR = 0x10000000
DEFAULT_ENTRY_OFFSET = 0x80
# Lỗi do ảnh/cấu hình sai: gửi lại vô ích, báo ngay. Các mã còn lại (CRC, thời gian, số thứ tự) có thể do nhiễu.
FATAL_ERRORS = (bp.ERR_RANGE, bp.ERR_LENGTH, bp.ERR_ENTRY)


class ByteStream(Protocol):
    def write(self, data: bytes) -> None: ...
    def read(self, size: int, timeout: float) -> bytes: ...


class BootError(Exception):
    """Phiên nạp thất bại. `code` là mã lỗi ERR_* do board báo (None nếu không phải lỗi từ board)."""

    def __init__(self, message: str, code: int | None = None):
        super().__init__(message)
        self.code = code


class _Restart(Exception):
    """Hủy phiên hiện tại, quay lại chờ 'C' (nội bộ)."""


def crc32(data: bytes) -> int:
    return zlib.crc32(data) & 0xFFFFFFFF


def build_header(load_addr: int, entry: int, length: int, image_crc: int) -> bytes:
    body = struct.pack("<5I", bp.BOOT_MAGIC, load_addr, entry, length, image_crc)
    return body + struct.pack("<I", crc32(body))


def build_block(seq: int, data: bytes) -> bytes:
    if not 1 <= len(data) <= bp.BLOCK_MAX:
        raise ValueError(f"khối phải dài 1..{bp.BLOCK_MAX} byte")
    meta = struct.pack("<BH", seq & 0xFF, len(data))
    return bytes([bp.CTL_STX]) + meta + data + struct.pack("<I", crc32(meta + data))


def split_blocks(image: bytes, size: int = bp.BLOCK_MAX) -> list[bytes]:
    return [image[i : i + size] for i in range(0, len(image), size)]


class BootClient:
    """Máy trạng thái phía PC. Một lần `load()` có thể thử lại cả phiên tối đa `session_retries` lần."""

    def __init__(
        self,
        stream: ByteStream,
        *,
        ready_timeout: float = 30.0,
        response_timeout: float = 3.0,
        block_retries: int = bp.RETRY_MAX,
        session_retries: int = 3,
        block_size: int = bp.BLOCK_MAX,
        log: Callable[[str], None] | None = None,
        progress: Callable[[int, int], None] | None = None,
    ):
        self.s = stream
        self.ready_timeout = ready_timeout
        self.response_timeout = response_timeout  # lớn hơn BYTE_TIMEOUT_MS của board để thấy CAN ERR_TIMEOUT trước
        self.block_retries = block_retries
        self.session_retries = session_retries
        self.block_size = block_size  # nhỏ hơn BLOCK_MAX để thử số thứ tự quay vòng hoặc đường truyền xấu
        self.log = log or (lambda _msg: None)
        self.progress = progress
        self.banner = bytearray()  # văn bản board gửi trước 'C'
        self.stats = {"nak": 0, "restarts": 0, "blocks": 0}

    # ---- mức byte ----------------------------------------------------------------------------------------------
    def _read1(self, timeout: float) -> int | None:
        b = self.s.read(1, timeout)
        return b[0] if b else None

    def wait_ready(self) -> None:
        """Đọc tới khi thấy 'C'. Văn bản board (banner) gom vào self.banner."""
        waited = 0.0
        step = bp.READY_PERIOD_MS / 1000.0 * 2
        while waited < self.ready_timeout:
            b = self._read1(step)
            if b is None:
                waited += step
            elif b == bp.CTL_READY:
                return
            else:
                self.banner.append(b)
        raise BootError("board không gửi 'C' (đang ở bộ nạp chưa? SW[17], reset, dây UART)")

    def _response(self) -> int:
        """Byte phản hồi điều khiển kế tiếp (ACK/NAK/CAN). Bỏ 'C' cũ và nhiễu; hết thời gian thì hủy phiên."""
        while True:
            b = self._read1(self.response_timeout)
            if b is None:
                raise _Restart("không có phản hồi")
            if b in (bp.CTL_ACK, bp.CTL_NAK, bp.CTL_CAN):
                return b

    def _need(self, what: str) -> int:
        b = self._read1(self.response_timeout)
        if b is None:
            raise _Restart(f"thiếu {what}")
        return b

    def _can(self, where: str) -> BootError | _Restart:
        code = self._need("mã lỗi")
        name = bp.ERR_CODES.get(code, f"mã {code}")
        self.log(f"board hủy ({where}): {name}")
        if code in FATAL_ERRORS:
            return BootError(f"board từ chối ảnh ({where}): {name}", code)
        return _Restart(f"board hủy phiên: {name}")

    # ---- một phiên ---------------------------------------------------------------------------------------------
    def _session(self, image: bytes, load_addr: int, entry: int) -> None:
        self.wait_ready()
        hdr = build_header(load_addr, entry, len(image), crc32(image))
        self.s.write(hdr)
        r = self._response()
        if r == bp.CTL_CAN:
            raise self._can("header")
        if r != bp.CTL_ACK:
            raise _Restart("phản hồi header không phải ACK")
        blocks = split_blocks(image, self.block_size)
        sent = 0
        for seq, data in enumerate(blocks):
            frame = build_block(seq, data)
            fails = 0
            while True:
                self.s.write(frame)
                self.stats["blocks"] += 1
                r = self._response()
                if r == bp.CTL_CAN:
                    raise self._can(f"khối {seq}")
                got = self._need("seq")
                if r == bp.CTL_ACK and got == seq & 0xFF:
                    break
                fails += 1
                self.stats["nak"] += 1
                self.log(f"khối {seq}: {'NAK' if r == bp.CTL_NAK else 'ACK sai seq'} lần {fails}")
                if fails >= self.block_retries:
                    raise _Restart(f"khối {seq} lỗi {fails} lần")
            sent += len(data)
            if self.progress:
                self.progress(sent, len(image))
        self.s.write(bytes([bp.CTL_END]))
        r = self._response()
        if r == bp.CTL_CAN:
            raise self._can("kết thúc")
        if r != bp.CTL_ACK:
            raise _Restart("phản hồi END không phải ACK")
        go = self.s.read(2, self.response_timeout)
        if go != b"GO":
            raise _Restart(f"thiếu 'GO' sau ACK (nhận {go!r})")

    def load(self, image: bytes, load_addr: int, entry: int) -> None:
        """Nạp `image` vào load_addr và cho board nhảy tới entry. Raise BootError nếu thất bại."""
        if not image:
            raise BootError("ảnh rỗng")
        if load_addr % 4 or entry % 4:
            raise BootError("load_addr và entry phải căn 4 byte")
        if not load_addr <= entry < load_addr + len(image):
            raise BootError("entry nằm ngoài ảnh")
        last: Exception | None = None
        for attempt in range(self.session_retries):
            try:
                self._session(image, load_addr, entry)
                self.log("ảnh đã nạp, board nhảy tới entry")
                return
            except _Restart as exc:
                self.stats["restarts"] += 1
                self.log(f"phiên {attempt + 1}/{self.session_retries} hủy: {exc}")
                last = exc
        raise BootError(f"nạp thất bại sau {self.session_retries} phiên: {last}")


# ---- file ảnh ---------------------------------------------------------------------------------------------------
def read_image(path: Path, addr: int | None, entry: int | None) -> tuple[bytes, int, int]:
    """Trả (ảnh, load_addr, entry). `.elf` lấy địa chỉ từ LMA và e_entry; `.bin` dùng mặc định hoặc đối số."""
    if path.suffix == ".elf":
        from elfimage import load_elf

        img = load_elf(path)
        base, blob = img.flatten()
        return blob, base if addr is None else addr, img.entry if entry is None else entry
    blob = path.read_bytes()
    base = DEFAULT_LOAD_ADDR if addr is None else addr
    return blob, base, base + DEFAULT_ENTRY_OFFSET if entry is None else entry


class SerialStream:
    """Bọc pyserial thành ByteStream."""

    def __init__(self, port: str, baud: int):
        try:
            import serial  # type: ignore[import-not-found]
        except ImportError as exc:
            raise SystemExit("cần pyserial: pip install pyserial") from exc
        self._ser = serial.Serial(port, baud, bytesize=8, parity="N", stopbits=1, timeout=0)

    def write(self, data: bytes) -> None:
        self._ser.write(data)
        self._ser.flush()

    def read(self, size: int, timeout: float) -> bytes:
        self._ser.timeout = timeout
        return self._ser.read(size)

    def close(self) -> None:
        self._ser.close()


def _int(s: str) -> int:
    return int(s, 0)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Nạp ảnh qua UART vào bootloader của SoC")
    sub = ap.add_subparsers(dest="cmd", required=True)
    ld = sub.add_parser("load", help="nạp một ảnh (.elf hoặc .bin)")
    ld.add_argument("image", type=Path)
    ld.add_argument("--port", required=True, help="cổng nối tiếp, ví dụ /dev/ttyUSB0")
    ld.add_argument("--baud", type=int, default=115200)
    ld.add_argument("--addr", type=_int, help="địa chỉ nạp (mặc định: từ ELF, hoặc 0x10000000 với .bin)")
    ld.add_argument("--entry", type=_int, help="địa chỉ nhảy tới (mặc định: e_entry, hoặc addr + 0x80)")
    ld.add_argument("--ready-timeout", type=float, default=30.0, help="giây chờ board gửi 'C' (nhấn reset khi đang chờ)")
    ld.add_argument("--monitor", type=float, default=0.0, help="sau khi nạp xong, in đầu ra của ứng dụng trong N giây")
    ld.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args(argv)

    blob, addr, entry = read_image(args.image, args.addr, args.entry)
    print(f"ảnh {len(blob)} byte, nạp tại 0x{addr:08x}, entry 0x{entry:08x}, crc32 0x{crc32(blob):08x}")
    stream = SerialStream(args.port, args.baud)

    def progress(done: int, total: int) -> None:
        print(f"\r{done}/{total} byte", end="", flush=True)

    client = BootClient(
        stream,
        ready_timeout=args.ready_timeout,
        log=(print if args.verbose else None),
        progress=progress,
    )
    try:
        print("chờ board (nhấn reset nếu cần)...")
        client.load(blob, addr, entry)
    except BootError as exc:
        print(f"\nLỖI: {exc}", file=sys.stderr)
        return 1
    print(f"\nxong: {client.stats['blocks']} lượt gửi khối, {client.stats['nak']} NAK, {client.stats['restarts']} lần thử lại phiên")
    if args.monitor > 0:
        waited = 0.0
        while waited < args.monitor:
            data = stream.read(256, 0.1)
            waited += 0.1
            if data:
                sys.stdout.write(data.decode("utf-8", "replace"))
                sys.stdout.flush()
    stream.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
