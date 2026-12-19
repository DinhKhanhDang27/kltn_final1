"""Test cho util/romgen.py, util/elfimage.py (generator tự viết cũng là mã của đồ án, CLAUDE.md quy tắc 11).
Tác giả: Phạm Chí Đạt."""
from __future__ import annotations

import struct
import subprocess
import sys
import zlib
from pathlib import Path

import pytest

UTIL = Path(__file__).resolve().parent
sys.path.insert(0, str(UTIL))
sys.path.insert(0, str(UTIL.parent / "sw" / "pc_app"))

import boot_proto as bp  # noqa: E402
import elfimage  # noqa: E402
import romgen  # noqa: E402
from elfimage import ElfError, Image, Segment  # noqa: E402

ROM = 16384
APP_OFF = 4096
CODE = APP_OFF + bp.APP_CODE_GAP


def make_elf(segments: list[tuple[int, bytes]], entry: int, machine: int = 0xF3, bits: int = 1) -> bytes:
    """ELF32 LE tối thiểu: mỗi đoạn một PT_LOAD."""
    phoff, phent = 52, 32
    data_off = phoff + phent * len(segments)
    hdr = b"\x7fELF" + bytes([bits, 1, 1, 0]) + bytes(8)
    hdr += struct.pack("<HHIIIIIHHHHHH", 2, machine, 1, entry, phoff, 0, 0, 52, phent, len(segments), 40, 0, 0)
    ph, blob, off = b"", b"", data_off
    for paddr, data in segments:
        ph += struct.pack("<IIIIIIII", 1, off, paddr, paddr, len(data), len(data), 5, 4)
        blob += data
        off += len(data)
    return hdr + ph + blob


# ---- elfimage ------------------------------------------------------------------------------------------------------
def test_parse_elf_segments_and_entry():
    img = elfimage.parse_elf(make_elf([(0x100, b"abcd"), (0x200, b"wxyz")], 0x100))
    assert img.entry == 0x100
    assert [(s.paddr, s.data) for s in img.segments] == [(0x100, b"abcd"), (0x200, b"wxyz")]


def test_flatten_fills_gaps_with_zero():
    base, blob = Image(0, [Segment(0x108, b"BB"), Segment(0x100, b"AA")]).flatten()
    assert base == 0x100 and blob == b"AA" + bytes(6) + b"BB"


def test_flatten_rejects_overlap_and_empty():
    with pytest.raises(ElfError):
        Image(0, [Segment(0, b"abcd"), Segment(2, b"xy")]).flatten()
    with pytest.raises(ElfError):
        Image(0, []).flatten()


def test_zero_size_segments_skipped():
    img = elfimage.parse_elf(make_elf([(0, b"ab"), (0x50, b"")], 0))
    assert len(img.segments) == 1


@pytest.mark.parametrize("blob", [b"nothing", make_elf([(0, b"ab")], 0, machine=0x3E), make_elf([(0, b"ab")], 0, bits=2)])
def test_parse_elf_rejects_bad_input(blob):
    with pytest.raises(ElfError):
        elfimage.parse_elf(blob)


def test_parse_elf_rejects_truncated_segment():
    blob = make_elf([(0, b"abcdefgh")], 0)
    with pytest.raises(ElfError):
        elfimage.parse_elf(blob[:-4])


# ---- build_rom -----------------------------------------------------------------------------------------------------
def boot_image(n: int = 100) -> Image:
    return Image(0x80, [Segment(0, bytes(range(n)))])


def app_image(n: int = 300, entry_off: int = 0x80) -> Image:
    return Image(CODE + entry_off, [Segment(CODE, bytes((i * 7) & 0xFF for i in range(n)))])


def test_boot_only_layout():
    rom, lay = romgen.build_rom(ROM, APP_OFF, boot_image())
    assert len(rom) == ROM and rom[:100] == bytes(range(100)) and not any(rom[100:])
    assert (lay.boot_bytes, lay.app_bytes) == (100, 0)


def test_app_header_and_placement():
    app = app_image(301)  # không bội của 4: phải đệm
    rom, lay = romgen.build_rom(ROM, APP_OFF, boot_image(), app)
    magic, entry, length, crc = struct.unpack_from("<4I", rom, APP_OFF)
    code = rom[CODE : CODE + length]
    assert (magic, entry, length) == (bp.APP_MAGIC, CODE + 0x80, 304)
    assert crc == zlib.crc32(code) and lay.app_bytes == 304
    assert code[:301] == app.segments[0].data and code[301:] == bytes(3)
    assert not any(rom[APP_OFF + 16 : CODE]) and not any(rom[CODE + 304 :])


@pytest.mark.parametrize(
    "kwargs,msg",
    [
        (dict(rom_bytes=0), "rom_bytes"),
        (dict(rom_bytes=ROM + 2), "rom_bytes"),
        (dict(app_offset=100), "app_offset"),
        (dict(app_offset=ROM + 256), "vượt"),
    ],
)
def test_bad_geometry(kwargs, msg):
    args = dict(rom_bytes=ROM, app_offset=APP_OFF, boot=boot_image())
    args.update(kwargs)
    with pytest.raises(romgen.RomError, match=msg):
        romgen.build_rom(**args)


def test_boot_too_big_for_bootmax():
    with pytest.raises(romgen.RomError, match="BootMaxBytes"):
        romgen.build_rom(ROM, APP_OFF, Image(0, [Segment(0, bytes(APP_OFF + 4))]))
    romgen.build_rom(ROM, APP_OFF, Image(0, [Segment(0, bytes(APP_OFF))]))  # đúng bằng giới hạn thì được


def test_boot_must_start_at_zero():
    with pytest.raises(romgen.RomError, match="0x0"):
        romgen.build_rom(ROM, APP_OFF, Image(0x100, [Segment(0x100, b"abcd")]))


def test_app_must_start_at_code_base():
    bad = Image(CODE + 4, [Segment(CODE + 4, bytes(64))])
    with pytest.raises(romgen.RomError, match="phải bắt đầu"):
        romgen.build_rom(ROM, APP_OFF, boot_image(), bad)


def test_app_must_fit_rom_exactly():
    fits = Image(CODE + 0x80, [Segment(CODE, bytes(ROM - CODE))])
    romgen.build_rom(ROM, APP_OFF, boot_image(), fits)
    over = Image(CODE + 0x80, [Segment(CODE, bytes(ROM - CODE + 4))])
    with pytest.raises(romgen.RomError, match="không vừa"):
        romgen.build_rom(ROM, APP_OFF, boot_image(), over)


@pytest.mark.parametrize("entry", [CODE + 2, CODE - 4, CODE + 300, 0])
def test_app_entry_validated(entry):
    bad = Image(entry, [Segment(CODE, bytes(300))])
    with pytest.raises(romgen.RomError, match="entry"):
        romgen.build_rom(ROM, APP_OFF, boot_image(), bad)


def test_deterministic():
    a = romgen.build_rom(ROM, APP_OFF, boot_image(), app_image())[0]
    b = romgen.build_rom(ROM, APP_OFF, boot_image(), app_image())[0]
    assert a == b


# ---- hex -----------------------------------------------------------------------------------------------------------
def test_hex_format_little_endian_one_word_per_line():
    rom = bytes([0x13, 0x00, 0x00, 0x00, 0xEF, 0xBE, 0xAD, 0xDE])
    assert romgen.to_hex(rom) == "00000013\ndeadbeef\n"


def test_hex_full_depth_and_roundtrip():
    rom, _ = romgen.build_rom(ROM, APP_OFF, boot_image(), app_image())
    lines = romgen.to_hex(rom).splitlines()
    assert len(lines) == ROM // 4 and all(len(x) == 8 and x == x.lower() for x in lines)
    back = b"".join(struct.pack("<I", int(x, 16)) for x in lines)  # như $readmemh rồi đọc word
    assert back == rom


# ---- dòng lệnh -----------------------------------------------------------------------------------------------------
def run_cli(*args):
    return subprocess.run([sys.executable, str(UTIL / "romgen.py"), *map(str, args)], capture_output=True, text=True)


def test_cli_elf_and_bin(tmp_path):
    boot_elf = tmp_path / "boot.elf"
    boot_elf.write_bytes(make_elf([(0, bytes(range(100)))], 0x80))
    app_bin = tmp_path / "app.bin"
    app_bin.write_bytes(bytes(200))
    out = tmp_path / "rom.hex"
    r = run_cli("--boot", boot_elf, "--app", app_bin, "--rom-bytes", ROM, "--app-offset", APP_OFF, "-o", out, "--bin", tmp_path / "rom.bin")
    assert r.returncode == 0, r.stderr
    assert "bootloader: 100 byte" in r.stdout and "ứng dụng nhúng: 200 byte" in r.stdout
    rom = (tmp_path / "rom.bin").read_bytes()
    assert len(rom) == ROM and struct.unpack_from("<I", rom, APP_OFF)[0] == bp.APP_MAGIC
    assert struct.unpack_from("<I", rom, APP_OFF + 4)[0] == CODE + 0x80  # entry mặc định của .bin
    assert out.read_text().splitlines()[0] == "03020100"


def test_cli_rejects_oversize(tmp_path):
    boot = tmp_path / "boot.bin"
    boot.write_bytes(bytes(APP_OFF + 4))
    r = run_cli("--boot", boot, "--rom-bytes", ROM, "--app-offset", APP_OFF, "-o", tmp_path / "x.hex")
    assert r.returncode == 1 and "BootMaxBytes" in r.stderr and not (tmp_path / "x.hex").exists()
