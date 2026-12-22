"""Test cho util/elfimage.py: tra ký hiệu trong .symtab (dùng cho console JTAG của jtag_tool.py, D109)."""
import struct

import pytest

import elfimage


def make_elf(symbols: dict[str, int], with_symtab: bool = True) -> bytes:
    """ELF32 LE RISC-V tối thiểu: header + (strtab, symtab) + bảng section header."""
    strtab = b"\0"
    syms = [b"\0" * 16]                                       # ký hiệu rỗng ở chỉ số 0
    for name, value in symbols.items():
        off = len(strtab)
        strtab += name.encode() + b"\0"
        syms.append(struct.pack("<IIIBBH", off, value, 0, 0x12, 0, 1))
    symtab = b"".join(syms)
    ehsize = 52
    str_off = ehsize
    sym_off = str_off + len(strtab)
    sym_off += -sym_off % 4
    shoff = sym_off + len(symtab)
    body = bytearray(shoff)
    body[str_off:str_off + len(strtab)] = strtab
    body[sym_off:sym_off + len(symtab)] = symtab
    sh = [b"\0" * 40,
          struct.pack("<IIIIIIIIII", 0, elfimage.SHT_STRTAB, 0, 0, str_off, len(strtab), 0, 0, 1, 0)]
    if with_symtab:
        sh.append(struct.pack("<IIIIIIIIII", 0, elfimage.SHT_SYMTAB, 0, 0, sym_off, len(symtab), 1, 1, 4, 16))
    ident = b"\x7fELF" + bytes([1, 1, 1]) + b"\0" * 9
    hdr = ident + struct.pack("<HHIIIIIHHHHHH", 2, 0xF3, 1, 0x10000080, 0, shoff, 0, ehsize, 32, 0, 40,
                              len(sh), 0)
    body[:ehsize] = hdr
    return bytes(body) + b"".join(sh)


def test_find_symbol_values():
    blob = make_elf({"_start": 0x10000080, "jcons": 0x10003400, "jcons_x": 0x1})
    assert elfimage.find_symbol(blob, "jcons") == 0x10003400
    assert elfimage.find_symbol(blob, "_start") == 0x10000080
    assert elfimage.find_symbol(blob, "jcon") is None          # không khớp tiền tố


def test_find_symbol_stripped_returns_none():
    assert elfimage.find_symbol(make_elf({"jcons": 4}, with_symtab=False), "jcons") is None


def test_find_symbol_rejects_non_elf():
    with pytest.raises(elfimage.ElfError):
        elfimage.find_symbol(b"\0" * 64, "x")
