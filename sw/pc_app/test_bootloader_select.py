"""Test chọn nguồn khởi động của bootloader C thật (BLK-BOOT-001 REQ-BOOT-001..003, 007, 010; TEST-BOOT-001..003, 008, 010)
chạy trên harness máy chủ (fw/boot/test/host_harness.c). Chưa chứng minh gì về Ibex hay thời gian chạy thật:
chỉ logic của bootloader trên mô hình thanh ghi mềm.
Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import struct
import sys
from pathlib import Path

import pytest

import boot_proto as bp
from boot_tool import BootClient
from conftest import BOOTRAM_BASE, SRAM_BASE, WINDOW_BYTES  # noqa: F401
from host_board import DEFAULT_CONFIG, HostBoard

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "util"))
from elfimage import Image, Segment  # noqa: E402
from romgen import build_rom  # noqa: E402

ROM_BYTES = DEFAULT_CONFIG["ROM_BYTES"]
APP_OFFSET = DEFAULT_CONFIG["BOOT_MAX_BYTES"]
CODE = APP_OFFSET + bp.APP_CODE_GAP


def start(exe, *args) -> HostBoard:
    return HostBoard(exe, *map(str, args))


@pytest.fixture
def boards(harness_exe):
    made: list[HostBoard] = []

    def make(*args):
        b = start(harness_exe, *args)
        made.append(b)
        return b

    yield make
    for b in made:
        b.close()


def text_of(b: HostBoard) -> str:
    return b.take_all().decode("ascii", "replace")


def rom_with_app(tmp_path: Path, app: bytes = bytes(range(256)) * 3, entry_off: int = 0x80, corrupt: str = "") -> Path:
    boot = Image(0, [Segment(0, b"\x13\x00\x00\x00" * 8)])
    img = Image(CODE + entry_off, [Segment(CODE, app)])
    rom, _ = build_rom(ROM_BYTES, APP_OFFSET, boot, img)
    rom = bytearray(rom)
    if corrupt == "crc":
        rom[CODE + 300] ^= 1
    elif corrupt == "magic":
        rom[APP_OFFSET] ^= 1
    elif corrupt == "entry":
        struct.pack_into("<I", rom, APP_OFFSET + 4, CODE + 2)
    elif corrupt == "length":
        struct.pack_into("<I", rom, APP_OFFSET + 8, ROM_BYTES)
    path = tmp_path / f"rom_{corrupt or 'ok'}.bin"
    path.write_bytes(rom)
    return path


# ---- banner và lý do reset (REQ-BOOT-002, TEST-BOOT-001) ---------------------------------------------------------
@pytest.mark.parametrize("cause,words", [(0x1, ["por"]), (0x2, ["wdt"]), (0x4, ["sw"]), (0x8, ["dm"]), (0x5, ["por", "sw"]), (0xF, ["por", "wdt", "sw", "dm"])])
def test_reset_cause_printed_then_cleared(boards, cause, words):
    b = boards("--boot-sel", 1, "--cause", cause)
    t = text_of(b)
    assert "reset: " + " ".join(words) in t
    assert b.regs()["reset_cause"] == 0  # chỉ xóa sau khi in (w1c)


def test_only_printed_cause_bits_cleared(boards):
    b = boards("--boot-sel", 1, "--cause", 0x1F)  # bit 4 không phải cờ đã định nghĩa: giữ nguyên
    assert b.regs()["reset_cause"] == 0x10


def test_reset_cause_none(boards):
    assert "reset: none" in text_of(boards("--boot-sel", 1))


def test_banner_never_contains_ready_char_before_c(boards):
    """Văn bản board không được chứa byte 'C' (0x43) vì PC coi nó là tín hiệu sẵn sàng."""
    for args in [("--boot-sel", 1, "--cause", 0xF), ("--s0", bp.JTAG_HANDOFF, "--s1", 0x2), ("--s0", bp.STAY_LOADER), ()]:
        t = boards(*args).take_all()
        text = t[: t.rfind(b"C")] if t.endswith(b"C") else t
        assert b"C" not in text, args


# ---- chọn nguồn (REQ-BOOT-003) -----------------------------------------------------------------------------------
def test_boot_sel_stays_in_loader_even_with_valid_app(boards, tmp_path):
    b = boards("--boot-sel", 1, "--rom", rom_with_app(tmp_path))
    assert text_of(b).endswith("uart\r\nC") and b.jumped_to is None


def test_valid_app_runs_when_boot_sel_zero(boards, tmp_path):
    b = boards("--boot-sel", 0, "--rom", rom_with_app(tmp_path))
    assert b.jumped_to == CODE + 0x80
    assert "app\r\n" in text_of(b)


def test_app_entry_offset_respected(boards, tmp_path):
    b = boards("--rom", rom_with_app(tmp_path, entry_off=0x100))
    assert b.jumped_to == CODE + 0x100


@pytest.mark.parametrize("corrupt", ["crc", "magic", "entry", "length"])
def test_invalid_app_falls_back_to_loader(boards, tmp_path, corrupt):
    b = boards("--rom", rom_with_app(tmp_path, corrupt=corrupt))
    t = text_of(b)
    assert b.jumped_to is None and "no app" in t and t.endswith("uart\r\nC")  # ERR-008


def test_blank_rom_has_no_app(boards):
    b = boards()
    assert b.jumped_to is None and "no app" in text_of(b)


def test_stay_loader_overrides_valid_app_and_is_one_shot(boards, tmp_path):
    rom = rom_with_app(tmp_path)
    b = boards("--s0", bp.STAY_LOADER, "--rom", rom)
    assert b.jumped_to is None and "uart" in text_of(b)
    assert b.regs()["scratch0"] == 0  # INV-002: xóa ngay sau khi đọc
    again = boards("--s0", b.regs()["scratch0"], "--rom", rom)  # lần reset sau với SCRATCH0 đã xóa
    assert again.jumped_to == CODE + 0x80


def test_jtag_handoff_jumps_to_scratch1_and_clears_flag(boards):
    entry = SRAM_BASE + 0x200
    b = boards("--s0", bp.JTAG_HANDOFF, "--s1", entry)
    assert b.jumped_to == entry and "jtag\r\n" in text_of(b)
    assert b.regs()["scratch0"] == 0


def test_jtag_handoff_beats_boot_sel(boards):
    assert boards("--boot-sel", 1, "--s0", bp.JTAG_HANDOFF, "--s1", SRAM_BASE).jumped_to == SRAM_BASE


@pytest.mark.parametrize("entry", [0x0, 0x80, SRAM_BASE - 4, BOOTRAM_BASE, BOOTRAM_BASE + 100, SRAM_BASE + 2, 0xFFFFFFFC, 0x40000000])
def test_jtag_handoff_bad_entry_goes_to_uart_loader(boards, entry):
    b = boards("--s0", bp.JTAG_HANDOFF, "--s1", entry)
    assert b.jumped_to is None and "jtag entry bad" in text_of(b)  # ERR-006
    assert b.regs()["scratch0"] == 0


def test_jtag_entry_last_valid_word(boards):
    assert boards("--s0", bp.JTAG_HANDOFF, "--s1", BOOTRAM_BASE - 4).jumped_to == BOOTRAM_BASE - 4


def test_unknown_scratch_value_ignored(boards, tmp_path):
    assert boards("--s0", 0x12345678, "--rom", rom_with_app(tmp_path)).jumped_to == CODE + 0x80


# ---- watchdog (REQ-BOOT-007, TEST-BOOT-008) ---------------------------------------------------------------------
def test_bootloader_pets_active_watchdog_while_waiting(boards):
    b = boards("--boot-sel", 1, "--wdt", 1)
    b.read(64, 0.5)
    assert b.regs()["pets"] > 0


def test_bootloader_pets_watchdog_while_waiting_for_blocks(boards):
    from boot_tool import build_header, crc32

    b = boards("--boot-sel", 1, "--wdt", 1)
    img = bytes(range(64))
    b.read(1, 0.1)
    b.write(build_header(SRAM_BASE, SRAM_BASE, len(img), crc32(img)))
    before = b.regs()["pets"]
    b.read(64, 1.0)  # chờ khối đầu, chưa tới hạn 2 giây
    assert b.regs()["pets"] > before


def test_bootloader_does_not_pet_inactive_watchdog(boards):
    b = boards("--boot-sel", 1, "--wdt", 0)
    b.read(64, 0.5)
    assert b.regs()["pets"] == 0


# ---- nạp rồi chạy cả đường client trên bootloader thật -----------------------------------------------------------
def test_load_via_client_after_decision(boards):
    b = boards("--boot-sel", 1)
    img = bytes(range(200))
    BootClient(b).load(img, SRAM_BASE, SRAM_BASE + 0x80)
    assert b.jumped_to == SRAM_BASE + 0x80 and b.mem(SRAM_BASE, 200) == img
