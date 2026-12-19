"""Testbench cocotb cho axi_mem ở chế độ ROM (ReadOnly = 1, InitFile = dv/init.hex).

Nhóm test: ROM1 nội dung khởi tạo đọc đúng (đơn lẻ và burst) · ROM2 ghi trả SLVERR đủ AW/W/B, nội dung không đổi ·
ROM3 ngoài vùng · ROM4 back-pressure và burst không hỗ trợ trên ROM.
"""
import random

import cocotb
from axi_mem_common import DECERR, DEPTH, FIXED, MEM_BYTES, OKAY, SLVERR, WRAP, init_bytes, rand_bytes, rand_span, setup

T = dict(timeout_time=2, timeout_unit="ms")


def done(tb):
    assert not tb.mon.viol, tb.mon.viol[:5]


@cocotb.test(**T)
async def test_rom1_init_read(dut):
    """ROM1: mọi word khớp InitFile (đọc từng word và burst 256 word); độ trễ 2, thông lượng 1 beat/cycle."""
    tb = await setup(dut, init_bytes(DEPTH))
    for i in range(DEPTH):
        r = await tb.rd(4 * i, 4)
        assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[4 * i:4 * i + 4]), i
    n0 = len(tb.mon.rlog)
    r = await tb.rd(0, MEM_BYTES)
    assert bytes(r.data) == bytes(tb.ref)
    b = tb.mon.rlog[n0]
    assert b["t_r"][0] - b["t_ar"] == 2 and b["t_r"] == list(range(b["t_r"][0], b["t_r"][0] + DEPTH))
    done(tb)


@cocotb.test(**T)
async def test_rom2_write_slverr(dut):
    """ROM2: ghi đơn và burst (1, 3, 16, 64 beat) → B = SLVERR sau khi nhận đủ W; nội dung không đổi; ghi byte lẻ cũng lỗi."""
    tb = await setup(dut, init_bytes(DEPTH))
    for nb in (1, 3, 16, 64):
        a = rand_span(nb)
        w = await tb.wr(a, rand_bytes(4 * nb))
        assert w.resp == SLVERR, nb
    w = await tb.wr(5, rand_bytes(3))
    assert w.resp == SLVERR
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_rom3_out_of_range(dut):
    """ROM3: đọc ngoài vùng → DECERR dữ liệu 0; ghi ngoài vùng → SLVERR (ReadOnly ưu tiên)."""
    tb = await setup(dut, init_bytes(DEPTH))
    for a in (MEM_BYTES, MEM_BYTES + 0x40, 0x00F0_0000):
        r = await tb.rd(a, 8)
        assert r.resp == DECERR and bytes(r.data) == bytes(8), hex(a)
        w = await tb.wr(a, rand_bytes(8))
        assert w.resp == SLVERR, hex(a)
    r = await tb.rd(MEM_BYTES - 4, 4)
    assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[-4:])
    done(tb)


@cocotb.test(**T)
async def test_rom4_backpressure_unsupported(dut):
    """ROM4: pause ngẫu nhiên mọi kênh; đọc burst đúng; FIXED/WRAP đọc → SLVERR; ghi vẫn SLVERR."""
    tb = await setup(dut, init_bytes(DEPTH))
    tb.pause_all()
    for _ in range(20):
        nb = random.choice([1, 2, 8, 16, 33])
        a = rand_span(nb)
        r = await tb.rd(a, 4 * nb)
        assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[a:a + 4 * nb])
        w = await tb.wr(a, rand_bytes(4 * nb))
        assert w.resp == SLVERR
    for burst, n in ((FIXED, 3), (WRAP, 4)):
        r = await tb.rd(0x40, 4 * n, burst=burst)
        assert r.resp == SLVERR and bytes(r.data) == bytes(4 * n)
    tb.unpause_all()
    await tb.check_all()
    done(tb)
