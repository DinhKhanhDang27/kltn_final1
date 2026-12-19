"""Testbench cocotb cho intmap (BLK-INTMAP-001, D86, D90): mô hình tham chiếu từng cycle viết độc lập với RTL.

Mô hình: RAW = irq_i; ENABLE (rw 15 bit); STATUS = RAW & ENABLE; irq_fast_o = STATUS; SW_IRQ.set (rw 1 bit) = irq_software_o.
Monitor ở sườn xuống so irq_fast_o, irq_software_o và dữ liệu đọc APB với mô hình mỗi cycle.
Nhóm test: IM1 giá trị reset và thanh ghi · IM2 che ngắt theo ENABLE · IM3 ngắt phần mềm · IM4 lỗi APB ·
IM5 ngẫu nhiên so mô hình (có reset).
"""
import os
import random

import cocotb
from apb_master import ApbMaster
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

RAW, ENABLE, STATUS, SW_IRQ = 0x0, 0x4, 0x8, 0xC
M15 = 0x7FFF


class Model:
    def __init__(self):
        self.reset()

    def reset(self):
        self.en, self.sw, self.irq = 0, 0, 0

    def fast(self):
        return self.irq & self.en

    def read(self, a):
        return {RAW: self.irq, ENABLE: self.en, STATUS: self.fast(), SW_IRQ: self.sw}.get(a)

    def step(self, irq_next, wr):
        if wr is not None:
            a, d = wr
            if a == ENABLE:
                self.en = d & M15
            elif a == SW_IRQ:
                self.sw = d & 1
        self.irq = irq_next


class Tb:
    def __init__(self, dut):
        self.dut = dut
        self.apb = ApbMaster(dut)
        self.m = Model()
        self.errors = []
        self.checks = 0
        cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())
        cocotb.start_soon(self._monitor())

    async def reset(self):
        d = self.dut
        self.apb.idle()
        d.irq_i.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")

    async def _monitor(self):
        d, m = self.dut, self.m
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                m.reset()
                continue
            irq = int(d.irq_i.value)
            m.irq = irq                                       # irq_i là mức tổ hợp: RAW/STATUS thấy ngay
            fast, sw = int(d.irq_fast_o.value), int(d.irq_software_o.value)
            if fast != m.fast() or sw != m.sw:
                self.errors.append(f"irq_fast_o={fast:#x}/{m.fast():#x} irq_software_o={sw}/{m.sw}")
            self.checks += 1
            req, rsp = int(d.apb_req_i.value), int(d.apb_rsp_o.value)
            psel, pen, pwr = (req >> 73) & 1, (req >> 72) & 1, (req >> 71) & 1
            addr, data, strb = (req >> 39) & 0xFFFFFFFF, (req >> 7) & 0xFFFFFFFF, (req >> 3) & 0xF
            wr = None
            if psel and pen and (rsp >> 33) & 1:
                valid = (addr & 0x3) == 0 and (addr & 0xF) in (RAW, ENABLE, STATUS, SW_IRQ)
                err = rsp & 1
                if pwr:
                    ok = valid and strb == 0xF
                    if err != (0 if ok else 1):
                        self.errors.append(f"pslverr ghi {addr:#x} = {err}")
                    if ok:
                        wr = (addr & 0xF, data)
                else:
                    exp = m.read(addr & 0xF) if valid else None
                    if exp is None:
                        if not (err == 1 and ((rsp >> 1) & 0xFFFFFFFF) == 0):
                            self.errors.append(f"đọc {addr:#x} phải lỗi")
                    elif err or ((rsp >> 1) & 0xFFFFFFFF) != exp:
                        self.errors.append(f"đọc {addr:#x} = {(rsp >> 1) & 0xFFFFFFFF:#x}, mô hình {exp:#x}")
            m.step(irq, wr)

    def check(self):
        assert self.checks > 10 and not self.errors, "; ".join(self.errors[:4])


async def mk(dut):
    tb = Tb(dut)
    await tb.reset()
    return tb


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_im1_reset_and_regs(dut):
    """IM1: giá trị reset; ghi/đọc ENABLE (15 bit), SW_IRQ (1 bit); RAW và STATUS chỉ đọc (ghi bị bỏ qua, không lỗi)."""
    tb = await mk(dut)
    for a in (RAW, ENABLE, STATUS, SW_IRQ):
        assert await tb.apb.read(a) == 0, hex(a)
    assert int(dut.irq_fast_o.value) == 0 and int(dut.irq_software_o.value) == 0
    await tb.apb.write(ENABLE, 0xFFFFFFFF)
    assert await tb.apb.read(ENABLE) == M15
    await tb.apb.write(ENABLE, 0x1234)
    assert await tb.apb.read(ENABLE) == 0x1234
    await tb.apb.write(RAW, 0xFFFF)                           # ro: bỏ qua
    await tb.apb.write(STATUS, 0xFFFF)
    assert await tb.apb.read(RAW) == 0 and await tb.apb.read(STATUS) == 0
    await tb.apb.write(SW_IRQ, 0xFFFFFFFE)
    assert await tb.apb.read(SW_IRQ) == 0
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_im2_masking(dut):
    """IM2: irq_fast_o = irq_i & ENABLE từng bit; RAW không bị che; STATUS = irq_fast_o."""
    tb = await mk(dut)
    for i in range(15):
        await tb.apb.write(ENABLE, 1 << i)
        for j in range(15):
            dut.irq_i.value = 1 << j
            await ClockCycles(dut.clk_i, 1)
            await Timer(1, unit="ns")
            assert int(dut.irq_fast_o.value) == ((1 << j) if i == j else 0), (i, j)
            assert (await tb.apb.read(RAW)) == (1 << j)
            assert (await tb.apb.read(STATUS)) == ((1 << j) if i == j else 0)
    dut.irq_i.value = M15
    await tb.apb.write(ENABLE, M15)
    await ClockCycles(dut.clk_i, 2)
    assert int(dut.irq_fast_o.value) == M15
    dut.irq_i.value = 0
    await ClockCycles(dut.clk_i, 2)
    assert int(dut.irq_fast_o.value) == 0, "ngắt là mức, hạ cùng nguồn"
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_im3_software_irq(dut):
    """IM3: SW_IRQ.set = 1 → irq_software_o = 1 (mức) độc lập ENABLE và irq_i; ghi 0 xóa."""
    tb = await mk(dut)
    await tb.apb.write(SW_IRQ, 1)
    await ClockCycles(dut.clk_i, 2)
    assert int(dut.irq_software_o.value) == 1 and int(dut.irq_fast_o.value) == 0
    await tb.apb.write(SW_IRQ, 0)
    await ClockCycles(dut.clk_i, 2)
    assert int(dut.irq_software_o.value) == 0
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_im4_apb_errors(dut):
    """IM4: PSLVERR khi địa chỉ trống, PADDR[1:0] ≠ 0, ghi với PSTRB ≠ 1111; giao dịch lỗi không đổi thanh ghi."""
    tb = await mk(dut)
    await tb.apb.write(ENABLE, 0x55)
    await tb.apb.write(ENABLE, 0x7FFF, strb=0x3, expect_err=True)
    assert await tb.apb.read(ENABLE) == 0x55
    await tb.apb.read(0x5, expect_err=True)
    await tb.apb.write(0x6, 1, expect_err=True)
    tb.check()


@cocotb.test(timeout_time=2000, timeout_unit="us")
async def test_im5_random(dut):
    """IM5: nguồn ngắt, ENABLE, SW_IRQ, đọc ngẫu nhiên và reset ngẫu nhiên; so mô hình từng cycle."""
    rnd = random.Random(int(os.environ.get("SEED", "3")))
    tb = await mk(dut)
    for it in range(1500):
        k = rnd.random()
        if k < 0.02:
            await tb.reset()
            continue
        if k < 0.35:
            dut.irq_i.value = rnd.getrandbits(15) if rnd.random() < 0.7 else (1 << rnd.randrange(15))
            await ClockCycles(dut.clk_i, rnd.randint(1, 4))
            continue
        a = rnd.choice([RAW, ENABLE, STATUS, SW_IRQ, 0x1, 0x5])
        if rnd.random() < 0.5:
            await tb.apb.read(a, expect_err=(a & 3) != 0)
        else:
            strb = 0xF if rnd.random() < 0.85 else rnd.choice([0, 1, 3, 7])
            await tb.apb.write(a, rnd.getrandbits(32), strb=strb, expect_err=((a & 3) != 0) or strb != 0xF)
    tb.check()
