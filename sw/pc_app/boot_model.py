#!/usr/bin/env python3
"""boot_model — mô hình tham chiếu Python của bên nhận (bộ nạp UART trên board), cùng giao thức với
fw/boot/bootloader.c (BLK-BOOT-001, mục "Giao thức nạp UART").

Dùng làm đối chứng độc lập để kiểm boot_tool.py và làm cơ sở so sánh với bootloader C thật chạy trên máy chủ
(fw/boot/test/host_harness.c, xem host_board.py). Chỉ mô hình phần nạp ảnh; chọn nguồn khởi động (JTAG, ứng dụng
nhúng) kiểm trên bootloader C.

Mô hình sự kiện với thời gian ảo (giây): `feed(bytes)` đưa byte từ PC vào, `advance(dt)` cho thời gian trôi
(sinh 'C' định kỳ, hết thời gian 2 giây...), `take_tx()` lấy các byte board đã gửi. Bên trong là một generator
viết sát từng bước của C: mỗi `yield timeout` là một lần chờ byte.

Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import struct
import sys
import zlib
from pathlib import Path
from typing import Generator

sys.path.insert(0, str(Path(__file__).resolve().parent))
import boot_proto as bp  # noqa: E402


def _crc(data: bytes) -> int:
    return zlib.crc32(data) & 0xFFFFFFFF


class BoardModel:
    def __init__(self, window_base: int = 0x10000000, window_bytes: int = 0x10000 - 0x800):
        self.window_base = window_base
        self.window_bytes = window_bytes
        self.mem = bytearray(window_bytes)
        self.jumped_to: int | None = None
        self.now = 0.0
        self.tx = bytearray()
        self._rx = bytearray()
        self.history: list[str] = []  # nhật ký sự kiện, để test dò (ví dụ mã lỗi đã gửi)
        self._gen = self._run()
        self._need: float | None = next(self._gen)  # timeout (giây) của lần chờ byte hiện tại
        self._wait_start = 0.0

    # ---- giao diện sự kiện --------------------------------------------------------------------------------------
    def feed(self, data: bytes) -> None:
        self._rx += data
        self._pump_rx()

    def take_tx(self) -> bytes:
        out = bytes(self.tx)
        self.tx.clear()
        return out

    def advance(self, dt: float) -> None:
        target = self.now + dt
        while self.jumped_to is None:
            if self._need is not None and not self._rx:
                deadline = self._wait_start + self._need
                if deadline <= target:
                    self.now = max(self.now, deadline)
                    self._step(None)  # hết thời gian
                    continue
            break
        self.now = max(self.now, target)

    # ---- bơm máy trạng thái -------------------------------------------------------------------------------------
    def _step(self, value: int | None) -> None:
        try:
            self._need = self._gen.send(value)
        except StopIteration:
            self._need = None
        self._wait_start = self.now

    def _pump_rx(self) -> None:
        while self._rx and self.jumped_to is None and self._need is not None:
            self._step(self._rx.pop(0))

    # ---- logic bộ nạp (bám sát fw/boot/bootloader.c) ------------------------------------------------------------
    def _byte(self, timeout_ms: int) -> Generator[float, int | None, int | None]:
        return (yield timeout_ms / 1000.0)

    def _drain(self) -> Generator[float, int | None, None]:
        while (yield bp.DRAIN_QUIET_MS / 1000.0) is not None:
            pass

    def _send_can(self, err: int) -> None:
        self.tx += bytes([bp.CTL_CAN, err])
        self.history.append(f"CAN {err}")

    def _header_check(self, h: bytes) -> int:
        magic, load, entry, length, _img, hcrc = struct.unpack("<6I", h)
        if magic != bp.BOOT_MAGIC:
            return bp.ERR_MAGIC
        if _crc(h[:20]) != hcrc:
            return bp.ERR_HDR_CRC
        if length == 0 or length > self.window_bytes:
            return bp.ERR_LENGTH
        end = load + length
        if load % 4 or not (self.window_base <= load and end <= self.window_base + self.window_bytes):
            return bp.ERR_RANGE
        if entry % 4 or not load <= entry < end:
            return bp.ERR_ENTRY
        return 0

    def _run(self) -> Generator[float, int | None, None]:
        while True:
            # chờ byte đầu của header, 'C' mỗi READY_PERIOD_MS
            self.tx.append(bp.CTL_READY)
            while True:
                c = yield bp.READY_PERIOD_MS / 1000.0
                if c is not None:
                    break
                self.tx.append(bp.CTL_READY)
            hdr = bytearray([c])
            timed_out = False
            for _ in range(bp.HDR_BYTES - 1):
                b = yield bp.BYTE_TIMEOUT_MS / 1000.0
                if b is None:
                    timed_out = True
                    break
                hdr.append(b)
            if timed_out:
                self._send_can(bp.ERR_TIMEOUT)
                continue
            err = self._header_check(bytes(hdr))
            if err:
                yield from self._drain()
                self._send_can(err)
                continue
            _m, load, entry, length, img_crc, _h = struct.unpack("<6I", bytes(hdr))
            self.tx.append(bp.CTL_ACK)
            ok_entry = yield from self._receive(load, length)
            if not ok_entry:
                continue
            if _crc(bytes(self.mem[load - self.window_base : load - self.window_base + length])) != img_crc:
                self._send_can(bp.ERR_IMG_CRC)
                continue
            self.tx += bytes([bp.CTL_ACK]) + b"GO"
            self.jumped_to = entry
            self.history.append(f"JUMP {entry:#x}")
            return

    def _receive(self, load: int, length: int) -> Generator[float, int | None, bool]:
        received, seq_exp, fails = 0, 0, 0
        while True:
            c = yield bp.BYTE_TIMEOUT_MS / 1000.0
            if c is None:
                self._send_can(bp.ERR_TIMEOUT)
                return False
            if c == bp.CTL_END:
                if received != length:
                    yield from self._drain()
                    self._send_can(bp.ERR_LENGTH)
                    return False
                return True
            if c != bp.CTL_STX:
                continue
            meta = bytearray()
            for _ in range(3):
                b = yield bp.BYTE_TIMEOUT_MS / 1000.0
                if b is None:
                    self._send_can(bp.ERR_TIMEOUT)
                    return False
                meta.append(b)
            seq = meta[0]
            blen = meta[1] | meta[2] << 8
            ok = dup = False
            if 1 <= blen <= bp.BLOCK_MAX:
                data = bytearray()
                for _ in range(blen + 4):
                    b = yield bp.BYTE_TIMEOUT_MS / 1000.0
                    if b is None:
                        self._send_can(bp.ERR_TIMEOUT)
                        return False
                    data.append(b)
                payload, tail = bytes(data[:blen]), bytes(data[blen:])
                if _crc(bytes(meta) + payload) == struct.unpack("<I", tail)[0]:
                    if seq == seq_exp and received + blen <= length:
                        ok = True
                    elif seq == (seq_exp - 1) & 0xFF and received != 0:
                        dup = True
            else:
                yield from self._drain()
            if ok:
                off = load - self.window_base + received
                self.mem[off : off + blen] = payload
                received += blen
                seq_exp = (seq_exp + 1) & 0xFF
            if ok or dup:
                fails = 0
                self.tx += bytes([bp.CTL_ACK, seq])
                continue
            fails += 1
            if fails >= bp.RETRY_MAX:
                self._send_can(bp.ERR_SEQ)
                return False
            self.tx += bytes([bp.CTL_NAK, seq])


class ModelStream:
    """ByteStream nối PC với BoardModel, thời gian ảo (không ngủ thật)."""

    STEP = 0.05

    def __init__(self, board: BoardModel):
        self.board = board
        self._buf = bytearray()
        self.writes: list[bytes] = []

    def write(self, data: bytes) -> None:
        self.writes.append(bytes(data))
        self.board.feed(data)
        self._buf += self.board.take_tx()

    def read(self, size: int, timeout: float) -> bytes:
        waited = 0.0
        self._buf += self.board.take_tx()
        while len(self._buf) < size and waited < timeout - 1e-9:
            dt = min(self.STEP, timeout - waited)
            self.board.advance(dt)
            waited += dt
            self._buf += self.board.take_tx()
        out = bytes(self._buf[:size])
        del self._buf[:size]
        return out
