"""Testbench cocotb cho axi_mem RAM có InitFile (ReadOnly = 0, InitFile = dv/init.hex).

Nhóm test: INI1 nội dung khởi tạo đọc đúng · INI2 ghi đè một phần (byte strobe) lên nội dung khởi tạo, phần còn lại giữ nguyên ·
INI3 reset không xóa nội dung đã ghi đè.
"""
import random

import cocotb
from axi_mem_common import DEPTH, MEM_BYTES, OKAY, init_bytes, rand_bytes, setup

T = dict(timeout_time=2, timeout_unit="ms")


def done(tb):
    assert not tb.mon.viol, tb.mon.viol[:5]


@cocotb.test(**T)
async def test_ini1_init_read(dut):
    """INI1: mọi word khớp InitFile ngay sau reset (chạy đầu tiên trong mô phỏng: các test sau ghi đè mảng nhớ)."""
    tb = await setup(dut, init_bytes(DEPTH))
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_ini2_overwrite_partial(dut):
    """INI2: ghi đè byte lẻ và burst lên nội dung khởi tạo; phần còn lại giữ nguyên."""
    tb = await setup(dut, init_bytes(DEPTH), wipe=True)
    for off, n in ((1, 1), (6, 3), (0x41, 7), (0x80, 32), (MEM_BYTES - 5, 5)):
        d = rand_bytes(n)
        assert (await tb.wr(off, d)).resp == OKAY
        tb.model_write(off, d)
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_ini3_reset_keeps_content(dut):
    """INI3: reset không khôi phục lại InitFile, cũng không xóa dữ liệu đã ghi."""
    tb = await setup(dut, init_bytes(DEPTH), wipe=True)
    d = rand_bytes(16)
    await tb.wr(0x10, d)
    tb.model_write(0x10, d)
    await tb.reset()
    await tb.check_all()
    done(tb)
