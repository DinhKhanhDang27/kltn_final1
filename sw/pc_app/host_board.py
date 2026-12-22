#!/usr/bin/env python3
"""host_board — dựng và điều khiển harness máy chủ của bootloader C (fw/boot/test/host_harness.c).

Cho phép chạy bootloader THẬT (không phải mô hình Python) với thời gian ảo tất định, qua cùng giao diện ByteStream
của boot_tool.py. Dùng trong test khi chưa có SoC mô phỏng. Cần `gcc` của máy chủ (không phải trình biên dịch RISC-V).

Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import select
import shutil
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
FW = ROOT / "fw"

# Cấu hình dựng cho harness (kích thước nhỏ để chạy nhanh; logic không phụ thuộc giá trị cụ thể).
DEFAULT_CONFIG = {
    "SYS_CLK_HZ": 50_000_000,
    "BAUD": 115_200,
    "ROM_BYTES": 16384,
    "BOOT_MAX_BYTES": 4096,
    "SRAM_BYTES": 16384,  # khớp fw/Makefile (DE0-Nano, D107)
    "BOOTRAM_BYTES": 2048,
}
SRAM_BASE = 0x10000000


def have_host_gcc() -> bool:
    return shutil.which("gcc") is not None


def build_harness(outdir: Path, config: dict[str, int] | None = None, extra: list[str] | None = None, boot_src: Path | None = None) -> Path:
    """Biên dịch bootloader.c (hoặc bản mutant boot_src) + lib + harness bằng gcc của máy chủ; trả đường dẫn file chạy."""
    cfg = {**DEFAULT_CONFIG, **(config or {})}
    outdir.mkdir(parents=True, exist_ok=True)
    defs = [f"-D{k}={v}" for k, v in cfg.items()] + ["-DFW_HOST"] + (extra or [])
    incs = ["-I" + str(FW / "common"), "-I" + str(FW / "lib")] + ["-I" + str(ROOT / "sw" / "include")]
    flags = ["-std=gnu11", "-O1", "-g", "-Wall", "-Wextra", "-Werror", "-Wno-unused-parameter", *defs, *incs]
    objs = []
    srcs = [
        (boot_src or FW / "boot/bootloader.c", ["-Dmain=bootloader_main"]),
        (FW / "lib/uart.c", []),
        (FW / "lib/crc32.c", []),
        (FW / "boot/test/host_harness.c", []),
    ]
    for src, more in srcs:
        obj = outdir / (src.stem + ".o")
        subprocess.run(["gcc", *flags, *more, "-c", str(src), "-o", str(obj)], check=True)
        objs.append(str(obj))
    exe = outdir / "host_boot"
    subprocess.run(["gcc", *objs, "-o", str(exe)], check=True)
    return exe


class HostBoard:
    """Một tiến trình harness. Giao diện: write/read (ByteStream), mem(), regs(), jumped_to."""

    STEP = 0.05  # giây ảo mỗi bước khi chờ
    IO_TIMEOUT = 20.0  # giây thật chờ harness phản hồi; quá hạn nghĩa là firmware treo

    def __init__(self, exe: Path, *args: str):
        self.proc = subprocess.Popen([str(exe), *map(str, args)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self._buf = bytearray()
        self.jumped_to: int | None = None
        self.exited = False
        self._settle()

    # ---- khung --------------------------------------------------------------------------------------------------
    def _read_exact(self, n: int) -> bytes:
        out = b""
        fd = self.proc.stdout.fileno()
        while len(out) < n:
            ready, _, _ = select.select([fd], [], [], self.IO_TIMEOUT)
            if not ready:
                raise TimeoutError("harness không phản hồi (firmware treo?)")
            chunk = self.proc.stdout.read1(n - len(out))
            if not chunk:
                err = self.proc.stderr.read().decode("utf-8", "replace")
                raise EOFError(f"harness đã thoát: {err.strip()}")
            out += chunk
        return out

    def _send(self, payload: bytes) -> None:
        self.proc.stdin.write(payload)
        self.proc.stdin.flush()

    def _settle(self, want: str | None = None) -> bytes | None:
        """Đọc khung tới khi rảnh ('I') hoặc đã nhảy ('J'); nếu want là 'M' hoặc 'R' thì trả payload khung đó."""
        got: bytes | None = None
        while True:
            t = self._read_exact(1).decode("ascii")
            if t == "U":
                (n,) = struct.unpack("<I", self._read_exact(4))
                self._buf += self._read_exact(n)
            elif t == "M":
                (n,) = struct.unpack("<I", self._read_exact(4))
                got = self._read_exact(n)
                if want == "M":
                    return got
            elif t == "R":
                got = self._read_exact(20)
                if want == "R":
                    return got
            elif t == "I":
                if want is None:
                    return None
            elif t == "J":
                (self.jumped_to,) = struct.unpack("<I", self._read_exact(4))
                self.exited = True
                return got
            else:
                raise RuntimeError(f"khung lạ từ harness: {t!r}")

    # ---- ByteStream ---------------------------------------------------------------------------------------------
    def write(self, data: bytes) -> None:
        if self.exited:
            return
        self._send(b"D" + struct.pack("<I", len(data)) + data)
        self._settle()

    def read(self, size: int, timeout: float) -> bytes:
        waited = 0.0
        while len(self._buf) < size and waited < timeout - 1e-9 and not self.exited:
            dt = min(self.STEP, timeout - waited)
            self._send(b"T" + struct.pack("<I", int(dt * 1e6)))
            self._settle()
            waited += dt
        out = bytes(self._buf[:size])
        del self._buf[:size]
        return out

    def take_all(self) -> bytes:
        out = bytes(self._buf)
        self._buf.clear()
        return out

    # ---- quan sát -----------------------------------------------------------------------------------------------
    def mem(self, addr: int, n: int) -> bytes:
        self._send(b"M" + struct.pack("<II", addr, n))
        return self._settle("M") or b""

    def regs(self) -> dict[str, int]:
        self._send(b"R")
        raw = self._settle("R") or b"\0" * 20
        cause, s0, s1, pets, wdt = struct.unpack("<5I", raw)
        return {"reset_cause": cause, "scratch0": s0, "scratch1": s1, "pets": pets, "wdt_active": wdt}

    def close(self) -> None:
        if self.proc.poll() is None:
            try:
                self._send(b"Q")
            except (BrokenPipeError, OSError):
                pass
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        for f in (self.proc.stdin, self.proc.stdout, self.proc.stderr):
            if f:
                f.close()


if __name__ == "__main__":
    out = build_harness(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "build" / "fw_host")
    print(out)
