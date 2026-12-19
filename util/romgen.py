#!/usr/bin/env python3
"""romgen — tạo ảnh BootROM `.hex` (một word 32 bit little-endian mỗi dòng, dùng $readmemh) từ ELF hoặc bin.

Bố cục ROM (BLK-BOOT-001, mục "Bố cục ROM"):
  0x0000                        bảng vector + bootloader (phải vừa trong AppOffset)
  AppOffset                     header ứng dụng nhúng 16 byte: APP_MAGIC, entry, length, crc32 (little-endian)
  AppOffset + APP_CODE_GAP      mã ứng dụng nhúng (căn 256 byte để mtvec dùng được), chạy tại chỗ
Phần ROM còn lại điền bằng 0. Cùng một file `.hex` cho ROM FPGA (khởi tạo M9K) và ROM ASIC (REQ-BOOT-013);
cùng đầu vào cho đầu ra giống nhau từng byte.

Đầu vào: `.elf` (địa chỉ lấy từ LMA của các đoạn PT_LOAD, entry từ e_entry) hoặc file nhị phân (bootloader đặt ở
--boot-addr, mặc định 0; ứng dụng đặt ở AppOffset + APP_CODE_GAP, entry mặc định = +0x80, đổi bằng --app-entry).

Thoát mã 1 và in lỗi nếu ảnh không vừa ROM, bootloader vượt AppOffset, hoặc ứng dụng sai vị trí/căn lề.

Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import argparse
import struct
import sys
import zlib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(ROOT / "sw" / "pc_app"))

import boot_proto as bp  # noqa: E402  (sinh bởi util/bootprotogen.py)
from elfimage import Image, Segment, load_elf  # noqa: E402


class RomError(ValueError):
    pass


@dataclass
class RomLayout:
    rom_bytes: int
    boot_bytes: int
    app_offset: int
    app_bytes: int  # 0 nếu không có ứng dụng


def _load(path: str, default_base: int, default_entry: int | None) -> Image:
    p = Path(path)
    if p.suffix == ".elf":
        return load_elf(p)
    data = p.read_bytes()
    return Image(default_entry if default_entry is not None else default_base, [Segment(default_base, data)])


def build_rom(rom_bytes: int, app_offset: int, boot: Image, app: Image | None = None) -> tuple[bytes, RomLayout]:
    """Ghép bootloader và (tùy chọn) ứng dụng nhúng thành ảnh ROM dài đúng rom_bytes."""
    if rom_bytes <= 0 or rom_bytes % 4:
        raise RomError("rom_bytes phải là bội số dương của 4")
    if app_offset % 256 or app_offset <= 0:
        raise RomError("app_offset phải là bội số dương của 256 (mtvec)")
    if app_offset > rom_bytes:
        raise RomError("app_offset vượt kích thước ROM")
    rom = bytearray(rom_bytes)

    base, blob = boot.flatten()
    if base != 0:
        raise RomError(f"bootloader phải bắt đầu ở 0x0, thực tế 0x{base:x}")
    if len(blob) > app_offset:
        raise RomError(f"bootloader {len(blob)} byte vượt giới hạn BootMaxBytes = {app_offset} byte")
    rom[0 : len(blob)] = blob

    app_bytes = 0
    if app is not None:
        code_base = app_offset + bp.APP_CODE_GAP
        abase, ablob = app.flatten()
        ablob += b"\0" * (-len(ablob) % 4)
        if abase != code_base:
            raise RomError(f"ứng dụng nhúng phải bắt đầu ở 0x{code_base:x} (AppOffset + {bp.APP_CODE_GAP}), thực tế 0x{abase:x}")
        if code_base + len(ablob) > rom_bytes:
            raise RomError(f"ứng dụng {len(ablob)} byte không vừa ROM {rom_bytes} byte (còn {rom_bytes - code_base} byte)")
        if app.entry % 4 or not code_base <= app.entry < code_base + len(ablob):
            raise RomError(f"entry 0x{app.entry:x} của ứng dụng ngoài ảnh hoặc không căn 4 byte")
        rom[code_base : code_base + len(ablob)] = ablob
        hdr = struct.pack("<4I", bp.APP_MAGIC, app.entry, len(ablob), zlib.crc32(ablob))
        assert len(hdr) == bp.APP_HDR_BYTES
        rom[app_offset : app_offset + len(hdr)] = hdr
        app_bytes = len(ablob)
    return bytes(rom), RomLayout(rom_bytes, len(blob), app_offset, app_bytes)


def to_hex(rom: bytes) -> str:
    """Một word little-endian 8 chữ số hex viết thường mỗi dòng."""
    return "".join(f"{struct.unpack_from('<I', rom, i)[0]:08x}\n" for i in range(0, len(rom), 4))


def summary(lay: RomLayout) -> str:
    lines = [
        f"bootloader: {lay.boot_bytes} byte (giới hạn BootMaxBytes {lay.app_offset}, còn {lay.app_offset - lay.boot_bytes})",
    ]
    if lay.app_bytes:
        end = lay.app_offset + bp.APP_CODE_GAP + lay.app_bytes
        lines.append(f"ứng dụng nhúng: {lay.app_bytes} byte tại 0x{lay.app_offset + bp.APP_CODE_GAP:x}, header ở 0x{lay.app_offset:x}")
        used = end
    else:
        lines.append("ứng dụng nhúng: không có")
        used = lay.boot_bytes
    lines.append(f"ROM: dùng tới {used} / {lay.rom_bytes} byte ({100 * used / lay.rom_bytes:.1f} %), {lay.rom_bytes // 4} word")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Tạo ảnh BootROM .hex từ ELF hoặc bin")
    ap.add_argument("--boot", required=True, help="bootloader (.elf hoặc .bin)")
    ap.add_argument("--app", help="ứng dụng nhúng (.elf hoặc .bin), tùy chọn")
    ap.add_argument("--rom-bytes", type=lambda s: int(s, 0), required=True, help="kích thước ROM (byte)")
    ap.add_argument("--app-offset", type=lambda s: int(s, 0), required=True, help="AppOffset = BootMaxBytes (byte)")
    ap.add_argument("--boot-addr", type=lambda s: int(s, 0), default=0, help="địa chỉ đặt bootloader khi là .bin")
    ap.add_argument("--app-entry", type=lambda s: int(s, 0), help="entry của ứng dụng khi là .bin (mặc định = code + 0x80)")
    ap.add_argument("-o", "--output", required=True, help="file .hex")
    ap.add_argument("--bin", help="ghi thêm ảnh ROM nhị phân")
    args = ap.parse_args(argv)
    try:
        boot = _load(args.boot, args.boot_addr, None)
        app = None
        if args.app:
            code_base = args.app_offset + bp.APP_CODE_GAP
            app = _load(args.app, code_base, args.app_entry if args.app_entry is not None else code_base + 0x80)
        rom, lay = build_rom(args.rom_bytes, args.app_offset, boot, app)
    except (RomError, ValueError, OSError) as exc:
        print(f"romgen: LỖI: {exc}", file=sys.stderr)
        return 1
    Path(args.output).write_text(to_hex(rom), encoding="ascii")
    if args.bin:
        Path(args.bin).write_bytes(rom)
    print(summary(lay))
    print(f"OK: {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
