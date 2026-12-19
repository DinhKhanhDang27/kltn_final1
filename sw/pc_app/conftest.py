"""Fixture dùng chung cho test của boot_tool: hai bên nhận (mô hình Python và bootloader C thật chạy trên máy chủ)."""
from __future__ import annotations

import os
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent))

import boot_proto as bp  # noqa: E402
from boot_model import BoardModel, ModelStream  # noqa: E402
from boot_tool import build_block, build_header, crc32  # noqa: E402
from host_board import DEFAULT_CONFIG, SRAM_BASE, HostBoard, build_harness, have_host_gcc  # noqa: E402

BOOTRAM_BASE = SRAM_BASE + DEFAULT_CONFIG["SRAM_BYTES"] - DEFAULT_CONFIG["BOOTRAM_BYTES"]
WINDOW_BYTES = BOOTRAM_BASE - SRAM_BASE


@pytest.fixture(scope="session")
def harness_exe(tmp_path_factory):
    if os.environ.get("BOOT_HARNESS_EXE"):  # util/fw_mutate.py dựng sẵn harness từ bản mutant
        return Path(os.environ["BOOT_HARNESS_EXE"])
    if not have_host_gcc():
        pytest.skip("không có gcc của máy chủ")
    return build_harness(tmp_path_factory.mktemp("host_boot"))


class Rig:
    """Một bên nhận cùng giao diện: stream, mem(), jumped_to, close()."""

    kind = ""

    def wait_c(self, limit: float = 5.0) -> bytes:
        """Đọc tới khi thấy 'C'; trả văn bản đã đọc trước đó."""
        text = bytearray()
        waited = 0.0
        while waited < limit:
            b = self.stream.read(1, 0.1)
            if not b:
                waited += 0.1
            elif b[0] == bp.CTL_READY:
                return bytes(text)
            else:
                text += b
        raise AssertionError(f"không thấy 'C' trong {limit} s")

    def reply(self, n: int, timeout: float = 3.0) -> bytes:
        return self.stream.read(n, timeout)

    def send_ok_header(self, data: bytes, load: int = SRAM_BASE, entry: int | None = None) -> None:
        self.wait_c()
        self.stream.write(build_header(load, load if entry is None else entry, len(data), crc32(data)))
        assert self.reply(1) == bytes([bp.CTL_ACK])


class ModelRig(Rig):
    kind = "model"

    def __init__(self):
        self.board = BoardModel(SRAM_BASE, WINDOW_BYTES)
        self.stream = ModelStream(self.board)

    @property
    def jumped_to(self):
        return self.board.jumped_to

    def mem(self, addr: int, n: int) -> bytes:
        return bytes(self.board.mem[addr - SRAM_BASE : addr - SRAM_BASE + n])

    def close(self):
        pass


class CRig(Rig):
    kind = "c"

    def __init__(self, exe):
        self.hb = HostBoard(exe, "--boot-sel", "1")
        self.stream = self.hb

    @property
    def jumped_to(self):
        return self.hb.jumped_to

    def mem(self, addr: int, n: int) -> bytes:
        return self.hb.mem(addr, n)

    def close(self):
        self.hb.close()


@pytest.fixture(params=["model", "c"])
def rig(request, harness_exe):
    r = ModelRig() if request.param == "model" else CRig(harness_exe)
    yield r
    r.close()


def block_frames(data: bytes):
    return [build_block(i, data[o : o + bp.BLOCK_MAX]) for i, o in enumerate(range(0, len(data), bp.BLOCK_MAX))]


__all__ = ["BOOTRAM_BASE", "WINDOW_BYTES", "SRAM_BASE", "struct", "crc32", "build_header", "build_block", "block_frames"]
