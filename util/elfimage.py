#!/usr/bin/env python3
"""elfimage — đọc ELF32 little-endian thành các đoạn nạp (PT_LOAD) tại địa chỉ vật lý (LMA).

Dùng chung cho util/romgen.py và sw/pc_app/boot_tool.py. Không phụ thuộc thư viện ngoài.
Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import struct
from dataclasses import dataclass
from pathlib import Path

PT_LOAD = 1
SHT_SYMTAB = 2
SHT_STRTAB = 3


class ElfError(ValueError):
    pass


@dataclass
class Segment:
    paddr: int
    data: bytes


@dataclass
class Image:
    """Ảnh nạp: các đoạn rời rạc và điểm vào."""

    entry: int
    segments: list[Segment]

    def flatten(self) -> tuple[int, bytes]:
        """Gộp các đoạn thành một khối liên tục từ địa chỉ thấp nhất; khe trống điền 0."""
        if not self.segments:
            raise ElfError("ELF không có đoạn nạp nào có dữ liệu")
        segs = sorted(self.segments, key=lambda s: s.paddr)
        base = segs[0].paddr
        end = max(s.paddr + len(s.data) for s in segs)
        buf = bytearray(end - base)
        covered = 0
        for s in segs:
            if s.paddr < base + covered and covered:
                raise ElfError(f"hai đoạn nạp chồng nhau tại 0x{s.paddr:08x}")
            buf[s.paddr - base : s.paddr - base + len(s.data)] = s.data
            covered = s.paddr - base + len(s.data)
        return base, bytes(buf)


def parse_elf(blob: bytes) -> Image:
    if blob[:4] != b"\x7fELF":
        raise ElfError("không phải ELF")
    if blob[4] != 1 or blob[5] != 1:
        raise ElfError("chỉ hỗ trợ ELF32 little-endian")
    (_, machine, _, entry, phoff, _, _, _, phentsize, phnum, _, _, _) = struct.unpack_from("<HHIIIIIHHHHHH", blob, 16)
    if machine != 0xF3:
        raise ElfError(f"không phải RISC-V (e_machine=0x{machine:x})")
    segs: list[Segment] = []
    for i in range(phnum):
        p_type, p_off, _, p_paddr, p_filesz, _, _, _ = struct.unpack_from("<IIIIIIII", blob, phoff + i * phentsize)
        if p_type == PT_LOAD and p_filesz > 0:
            if p_off + p_filesz > len(blob):
                raise ElfError("đoạn nạp vượt quá file")
            segs.append(Segment(p_paddr, blob[p_off : p_off + p_filesz]))
    return Image(entry, segs)


def load_elf(path: str | Path) -> Image:
    return parse_elf(Path(path).read_bytes())


def find_symbol(blob: bytes, name: str) -> int | None:
    """Giá trị (địa chỉ) của ký hiệu `name` trong bảng .symtab; None nếu không có hoặc ELF đã strip."""
    if blob[:4] != b"\x7fELF" or blob[4] != 1 or blob[5] != 1:
        raise ElfError("chỉ hỗ trợ ELF32 little-endian")
    shoff, = struct.unpack_from("<I", blob, 32)
    shentsize, shnum = struct.unpack_from("<HH", blob, 46)
    want = name.encode()
    for i in range(shnum):
        _, sh_type, _, _, sh_off, sh_size, sh_link, _, _, sh_entsize = struct.unpack_from(
            "<IIIIIIIIII", blob, shoff + i * shentsize)
        if sh_type != SHT_SYMTAB or sh_entsize == 0:
            continue
        str_off, = struct.unpack_from("<I", blob, shoff + sh_link * shentsize + 16)
        for k in range(sh_size // sh_entsize):
            st_name, st_value = struct.unpack_from("<II", blob, sh_off + k * sh_entsize)
            end = blob.index(b"\0", str_off + st_name)
            if blob[str_off + st_name : end] == want:
                return st_value
    return None


def symbol_address(path: str | Path, name: str) -> int | None:
    return find_symbol(Path(path).read_bytes(), name)
