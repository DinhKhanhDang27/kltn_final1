"""Testbench cocotb cho dma (D94, D95): AxiMaster (cổng thanh ghi) + AxiRamRead (bộ nhớ nguồn) + bộ nhận AXIS tự viết.

Nhóm test: DM1 chuyển cơ bản, đảo byte, tuser · DM2 độ dài không chia hết 4 (tkeep dồn trái) · DM3 chia burst
(DmaMaxBurst, biên 4 KB) · DM4 backpressure AXIS + chậm bộ nhớ · DM5 RRESP lỗi · DM6 LEN = 0 · DM7 START khi bận,
chuyển liên tiếp, ngắt · DM8 thanh ghi · DM9 reset giữa lúc chuyển.
Bộ nhận AXIS ghi từng beat (tdata, tkeep, tlast, tuser) ở cạnh xuống và kiểm valid/payload ổn định tới khi tready.
Monitor AR kiểm: địa chỉ liên tục, không vượt biên 4 KB, arlen + 1 ≤ DmaMaxBurst.
Địa chỉ thanh ghi (offset): SRC_ADDR 0x00, LEN 0x04, TUSER_LO 0x08, TUSER_HI 0x0C, CTRL 0x10, STATUS 0x14,
BYTES_DONE 0x18, INTR_STATE 0x1C, INTR_ENABLE 0x20.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge
from cocotbext.axi import AxiBus, AxiMaster, AxiRamRead, AxiReadBus
from cocotbext.axi.constants import AxiResp

MB = int(os.environ.get("PARAM_DmaMaxBurst", "16"))
IW = int(os.environ.get("PARAM_IdWidth", "4"))
SRC, LEN, TLO, THI, CTRL, STATUS, BYTES, ISTATE, IENA = 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C, 0x20
MEM_SIZE = 1 << 16


def swap(w):
    return int.from_bytes(w.to_bytes(4, "little"), "big")


class Tb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.axi = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False)
        self.ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False,
                              size=MEM_SIZE)
        self.beats = []              # (tdata, tkeep, tlast, tuser)
        self.ars = []                # (addr, len)
        self.violations = []
        self.tready_gen = itertools.repeat(True)
        self.mon = cocotb.start_soon(self._monitor())

    async def reset(self, cycles=4):
        d = self.dut
        d.inject_rerr.value = 0
        d.msg_tready.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, cycles)
        d.rst_ni.value = 1
        await ClockCycles(d.clk_i, 2)

    async def _monitor(self):
        d = self.dut
        pend = None            # (tdata, tkeep, tlast, tuser) đang chờ ready
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                pend = None
                d.msg_tready.value = 0
                continue
            ready = 1 if next(self.tready_gen) else 0
            d.msg_tready.value = ready
            # AR
            if int(d.m_axi_arvalid.value) and int(d.m_axi_arready.value):
                a, n = int(d.m_axi_araddr.value), int(d.m_axi_arlen.value)
                self.ars.append((a, n))
                if n + 1 > MB:
                    self.violations.append(f"arlen+1 = {n + 1} > DmaMaxBurst {MB}")
                if (a >> 12) != ((a + 4 * n) >> 12):
                    self.violations.append(f"burst vượt biên 4 KB: addr={a:#x} len={n}")
                if a & 3:
                    self.violations.append(f"araddr không căn 4 byte: {a:#x}")
            # AXIS
            if int(d.msg_tvalid.value):
                cur = (int(d.msg_tdata.value), int(d.msg_tkeep.value), int(d.msg_tlast.value), int(d.msg_tuser.value))
                if pend is not None and cur != pend:
                    self.violations.append(f"payload AXIS đổi khi valid chờ ready: {pend} → {cur}")
                if ready:
                    self.beats.append(cur)
                    pend = None
                else:
                    pend = cur
            elif pend is not None:
                self.violations.append("tvalid hạ khi chưa có tready")
                pend = None

    async def wr(self, off, v):
        w = await self.axi.write(off, v.to_bytes(4, "little"), awid=random.randrange(1 << IW))
        assert w.resp == AxiResp.OKAY, (hex(off), w.resp)

    async def rd(self, off):
        r = await self.axi.read(off, 4, arid=random.randrange(1 << IW))
        assert r.resp == AxiResp.OKAY, (hex(off), r.resp)
        return int.from_bytes(r.data, "little")

    async def program(self, src, n, tuser=0x1_2345_6789_ABCD & ((1 << 53) - 1)):
        await self.wr(SRC, src)
        await self.wr(LEN, n)
        await self.wr(TLO, tuser & 0xFFFFFFFF)
        await self.wr(THI, tuser >> 32)

    async def start_and_wait(self, timeout=20000):
        await self.wr(CTRL, 1)
        for _ in range(timeout):
            if (await self.rd(STATUS)) & 2:
                return
        raise AssertionError("DMA không xong")

    def fill(self, addr, n):
        data = bytes(random.getrandbits(8) for _ in range(n))
        self.ram.write(addr, data)
        return data

    def expect_beats(self, data, n, tuser):
        words = [int.from_bytes(data[i:i + 4].ljust(4, b"\0"), "little") for i in range(0, n, 4)]
        exp = []
        for i, w in enumerate(words):
            last = i == len(words) - 1
            rem = n % 4
            keep = 0b1111 if not last or rem == 0 else {1: 0b1000, 2: 0b1100, 3: 0b1110}[rem]
            exp.append((swap(w), keep, int(last), tuser))
        return exp


async def setup(dut):
    random.seed(int(os.environ.get("SEED", "17")))
    tb = Tb(dut)
    await tb.reset()
    return tb


TUSER = 0x1_2345_6789_ABCD & ((1 << 53) - 1)


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_dm1_basic(dut):
    """DM1: 64 byte; AXIS đúng thứ tự, đảo byte, tkeep đủ, tlast ở cuối, tuser đúng; BYTES_DONE, STATUS."""
    tb = await setup(dut)
    data = tb.fill(0x100, 64)
    await tb.program(0x100, 64, TUSER)
    await tb.start_and_wait()
    assert tb.beats == tb.expect_beats(data, 64, TUSER)
    st = await tb.rd(STATUS)
    assert st == 0b010, f"STATUS = {st:#x}"
    assert await tb.rd(BYTES) == 64
    assert not tb.violations, tb.violations


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_dm2_partial_last_word(dut):
    """DM2: độ dài 1, 2, 3, 5, 6, 7, 9, 13 byte: số beat = ceil(n/4), tkeep dồn trái, BYTES_DONE = n."""
    tb = await setup(dut)
    for n in (1, 2, 3, 5, 6, 7, 9, 13, 4, 8):
        tb.beats.clear()
        data = tb.fill(0x200, 16)
        await tb.program(0x200, n, TUSER)
        await tb.start_and_wait()
        assert tb.beats == tb.expect_beats(data, n, TUSER), (n, tb.beats)
        assert await tb.rd(BYTES) == n, n
    assert not tb.violations, tb.violations


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_dm3_burst_split(dut):
    """DM3: 1 KB, và message cắt ngang biên 4 KB; burst ≤ DmaMaxBurst, không vượt 4 KB, địa chỉ liên tục."""
    tb = await setup(dut)
    for src, n in [(0x1000, 1024), (0x1F80, 600), (0x2FFC, 13), (0x3FF0, 4096 + 7), (0x400, 1)]:
        tb.beats.clear()
        tb.ars.clear()
        data = tb.fill(src, n)
        await tb.program(src, n, TUSER)
        await tb.start_and_wait()
        assert tb.beats == tb.expect_beats(data, n, TUSER), (hex(src), n)
        nxt = src
        for a, ln in tb.ars:
            assert a == nxt, f"địa chỉ burst không liên tục: {a:#x} != {nxt:#x}"
            nxt = a + 4 * (ln + 1)
        assert sum(ln + 1 for _, ln in tb.ars) == (n + 3) // 4
    assert not tb.violations, tb.violations


@cocotb.test(timeout_time=800, timeout_unit="us")
async def test_dm4_backpressure(dut):
    """DM4: tready AXIS ngẫu nhiên 50% và bộ nhớ chậm (R pause): dữ liệu vẫn đúng, payload ổn định."""
    tb = await setup(dut)
    tb.tready_gen = itertools.cycle([random.random() < 0.5 for _ in range(64)])
    tb.ram.ar_channel.set_pause_generator(itertools.cycle([random.random() < 0.4 for _ in range(32)]))
    tb.ram.r_channel.set_pause_generator(itertools.cycle([random.random() < 0.4 for _ in range(32)]))
    data = tb.fill(0x1F00, 700)
    await tb.program(0x1F00, 700, TUSER)
    await tb.start_and_wait(timeout=60000)
    assert tb.beats == tb.expect_beats(data, 700, TUSER)
    assert not tb.violations, tb.violations


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_dm5_read_error(dut):
    """DM5: RRESP lỗi: vẫn đủ số beat, tlast đúng, STATUS.err = 1, done = 1; START sau đó xóa err."""
    tb = await setup(dut)
    dut.inject_rerr.value = 1
    data = tb.fill(0x300, 40)
    await tb.program(0x300, 40, TUSER)
    await tb.start_and_wait()
    assert len(tb.beats) == 10 and tb.beats[-1][2] == 1 and sum(b[2] for b in tb.beats) == 1
    assert await tb.rd(STATUS) == 0b110
    dut.inject_rerr.value = 0
    tb.beats.clear()
    await tb.start_and_wait()
    assert await tb.rd(STATUS) == 0b010
    assert tb.beats == tb.expect_beats(data, 40, TUSER)


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_dm6_zero_len(dut):
    """DM6: LEN = 0: không AR, không AXIS; done = 1, err = 1; ngắt dùng được."""
    tb = await setup(dut)
    await tb.program(0x400, 0, TUSER)
    await tb.wr(IENA, 1)
    await tb.wr(CTRL, 1)
    await ClockCycles(dut.clk_i, 20)
    assert await tb.rd(STATUS) == 0b110
    assert not tb.ars and not tb.beats
    # LEN = 0 không phát ngắt (không có lần chuyển): INTR_STATE giữ 0
    assert await tb.rd(ISTATE) == 0


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_dm7_start_busy_and_irq(dut):
    """DM7: START khi bận bị bỏ qua; chuyển liên tiếp; irq_o = INTR_STATE & INTR_ENABLE; ghi 1 xóa INTR_STATE."""
    tb = await setup(dut)
    tb.tready_gen = itertools.cycle([False] * 6 + [True])
    data = tb.fill(0x500, 128)
    await tb.program(0x500, 128, TUSER)
    await tb.wr(IENA, 1)
    await tb.wr(CTRL, 1)
    assert (await tb.rd(STATUS)) & 1, "phải bận"
    await tb.wr(SRC, 0x900)                       # đổi thanh ghi khi bận không ảnh hưởng lần chuyển đang chạy
    await tb.wr(CTRL, 1)                          # START khi bận: bỏ qua
    for _ in range(4000):
        if (await tb.rd(STATUS)) & 2:
            break
    assert tb.beats == tb.expect_beats(data, 128, TUSER)
    assert len(tb.ars) >= 1 and all(a < 0x900 for a, _ in tb.ars)
    assert int(dut.irq.value) == 1 and await tb.rd(ISTATE) == 1
    await tb.wr(ISTATE, 1)
    assert await tb.rd(ISTATE) == 0 and int(dut.irq.value) == 0
    # chuyển lần hai
    tb.beats.clear()
    d2 = tb.fill(0x900, 128)
    await tb.start_and_wait()
    assert tb.beats == tb.expect_beats(d2, 128, TUSER)   # LEN vẫn 128 byte, nguồn là địa chỉ mới 0x900
    assert int(dut.irq.value) == 1
    await tb.wr(IENA, 0)
    assert int(dut.irq.value) == 0
    assert not tb.violations, tb.violations


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_dm8_registers(dut):
    """DM8: giá trị reset, ghi/đọc lại, TUSER_HI chỉ 21 bit, ghi partial strobe bị SLVERR, địa chỉ lạ SLVERR."""
    tb = await setup(dut)
    for off in (SRC, LEN, TLO, THI, CTRL, STATUS, BYTES, ISTATE, IENA):
        assert await tb.rd(off) == 0, hex(off)
    await tb.wr(SRC, 0xDEADBEEF)
    await tb.wr(LEN, 0x12345678)
    await tb.wr(TLO, 0xCAFEF00D)
    await tb.wr(THI, 0xFFFFFFFF)
    assert await tb.rd(SRC) == 0xDEADBEEF and await tb.rd(LEN) == 0x12345678
    assert await tb.rd(TLO) == 0xCAFEF00D and await tb.rd(THI) == 0x1FFFFF
    w = await tb.axi.write(LEN, b"\x01", awid=1)          # partial strobe
    assert w.resp == AxiResp.SLVERR
    assert await tb.rd(LEN) == 0x12345678
    r = await tb.axi.read(0x30, 4, arid=1)
    assert r.resp == AxiResp.SLVERR


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_dm9_reset_midflight(dut):
    """DM9: reset giữa lúc chuyển: về rảnh, không AXIS, thanh ghi về 0; sau đó chuyển bình thường."""
    tb = await setup(dut)
    tb.tready_gen = itertools.cycle([False, True, False, False])
    data = tb.fill(0x600, 512)
    await tb.program(0x600, 512, TUSER)
    await tb.wr(CTRL, 1)
    await ClockCycles(dut.clk_i, 30)
    assert 0 < len(tb.beats) < 128
    await tb.reset(cycles=5)
    await ClockCycles(dut.clk_i, 3)
    assert await tb.rd(STATUS) == 0 and await tb.rd(SRC) == 0
    n0 = len(tb.beats)
    await ClockCycles(dut.clk_i, 30)
    assert len(tb.beats) == n0, "còn AXIS sau reset"
    tb.beats.clear()
    tb.tready_gen = itertools.repeat(True)
    await tb.program(0x600, 512, TUSER)
    await tb.start_and_wait()
    assert tb.beats == tb.expect_beats(data, 512, TUSER)
