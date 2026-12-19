"""Testbench cocotb cho obi_axi_bridge (D84): trình lái OBI tự viết + AxiRam (cocotbext-axi, D96).

Nhóm test: OB1 đọc/ghi đơn · OB2 byte enable → wstrb · OB3 lỗi AXI → err_o · OB4 luồng yêu cầu liên tục (gnt chỉ khi rảnh,
phản hồi theo thứ tự) · OB5 AXI chậm (AW/W/B/AR/R pause) · OB6 reset giữa giao dịch · OB7 trường AXI cố định (ID, prot).
Monitor bất biến OBI (mọi test, mỗi cycle): gnt chỉ khi không có giao dịch outstanding; rvalid chỉ khi có outstanding;
rvalid không xuất hiện cùng cycle với gnt; payload AXI của kênh AW/W/AR ổn định khi valid chờ ready.
Quy ước lấy mẫu: lái đầu vào ngay sau sườn lên (+1 ns), lấy mẫu đầu ra ở sườn xuống cùng cycle.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotbext.axi import AxiBus, AxiRam

IW = int(os.environ.get("PARAM_IdWidth", "4"))
AXI_ID = 5
ATTR_PROT = 0b100


class Tb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.ram = AxiRam(AxiBus.from_prefix(dut, "m_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False,
                          size=1 << 16)
        self.violations = []
        self.gnts = 0
        self.rvalids = 0
        self.outstanding = 0
        self.mon = cocotb.start_soon(self._monitor())

    async def reset(self, cycles=4):
        d = self.dut
        d.req.value, d.we.value, d.addr.value, d.be.value, d.wdata.value = 0, 0, 0, 0, 0
        d.inject_err.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, cycles)
        d.rst_ni.value = 1
        await ClockCycles(d.clk_i, 2)
        self.outstanding = 0

    async def _monitor(self):
        d = self.dut
        pend = {}
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                self.outstanding = 0
                pend = {}
                continue
            gnt = int(d.req.value) and int(d.gnt.value)
            rv = int(d.rvalid.value)
            if int(d.gnt.value) and self.outstanding > 0:
                self.violations.append("gnt khi còn giao dịch outstanding")
            if rv and self.outstanding == 0:
                self.violations.append("rvalid không có giao dịch outstanding")
            if rv and gnt:
                self.violations.append("rvalid cùng cycle với gnt")
            if rv:
                self.outstanding -= 1
                self.rvalids += 1
            if gnt:
                self.outstanding += 1
                self.gnts += 1
            for ch, sigs in (("aw", ("awid", "awaddr", "awlen", "awsize", "awburst", "awprot")),
                             ("w", ("wdata", "wstrb", "wlast")),
                             ("ar", ("arid", "araddr", "arlen", "arsize", "arburst", "arprot"))):
                v = int(getattr(d, f"m_axi_{ch}valid").value)
                cur = tuple(int(getattr(d, f"m_axi_{s}").value) for s in sigs)
                if ch in pend and not (v and cur == pend[ch]):
                    self.violations.append(f"{ch}: valid/payload đổi khi chờ ready")
                    pend.pop(ch)
                if v and not int(getattr(d, f"m_axi_{ch}ready").value):
                    pend[ch] = cur
                else:
                    pend.pop(ch, None)

    def check(self):
        assert not self.violations, "; ".join(self.violations[:4])

    async def op(self, addr, we=0, be=0xF, wdata=0, timeout=400):
        """Một giao dịch OBI: trả (rdata, err). req giữ tới khi gnt, rồi hạ."""
        d = self.dut
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")
        d.req.value, d.addr.value, d.we.value, d.be.value, d.wdata.value = 1, addr, we, be, wdata
        for _ in range(timeout):
            await FallingEdge(d.clk_i)
            if int(d.gnt.value):
                break
            await RisingEdge(d.clk_i)
            await Timer(1, unit="ns")
        else:
            raise AssertionError("không có gnt")
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")
        d.req.value = 0
        for _ in range(timeout):
            await FallingEdge(d.clk_i)
            if int(d.rvalid.value):
                return int(d.rdata.value), int(d.err.value)
        raise AssertionError("không có rvalid")


async def setup(dut):
    random.seed(int(os.environ.get("SEED", "29")))
    tb = Tb(dut)
    await tb.reset()
    return tb


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_ob1_single_rw(dut):
    """OB1: ghi rồi đọc lại nhiều địa chỉ; dữ liệu có mặt trong RAM; không lỗi."""
    tb = await setup(dut)
    ref = {}
    for _ in range(30):
        a = 4 * random.randrange(0, 0x4000)
        v = random.getrandbits(32)
        _, err = await tb.op(a, we=1, wdata=v)
        assert not err
        ref[a] = v
    for a, v in ref.items():
        rd, err = await tb.op(a)
        assert rd == v and not err, hex(a)
        assert int.from_bytes(tb.ram.read(a, 4), "little") == v
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_ob2_byte_enables(dut):
    """OB2: be → wstrb: chỉ các byte được bật bị ghi."""
    tb = await setup(dut)
    base = 0x1000
    for be in range(1, 16):
        await tb.op(base, we=1, be=0xF, wdata=0x11223344)
        before = bytearray(tb.ram.read(base, 4))
        w = random.getrandbits(32)
        await tb.op(base, we=1, be=be, wdata=w)
        for b in range(4):
            if (be >> b) & 1:
                before[b] = (w >> (8 * b)) & 0xFF
        assert bytes(tb.ram.read(base, 4)) == bytes(before), f"be={be:#x}"
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_ob3_axi_error(dut):
    """OB3: resp lỗi → err_o = 1 cho cả ghi và đọc; sau đó giao dịch bình thường không lỗi."""
    tb = await setup(dut)
    dut.inject_err.value = 1
    _, e1 = await tb.op(0x40, we=1, wdata=1)
    rd, e2 = await tb.op(0x40)
    assert e1 == 1 and e2 == 1
    dut.inject_err.value = 0
    _, e3 = await tb.op(0x44, we=1, wdata=9)
    rd, e4 = await tb.op(0x44)
    assert e3 == 0 and e4 == 0 and rd == 9
    tb.check()


@cocotb.test(timeout_time=600, timeout_unit="us")
async def test_ob4_back_to_back(dut):
    """OB4: req giữ liên tục, mỗi lần gnt đổi sang yêu cầu kế; số gnt = số rvalid; đúng thứ tự; monitor bất biến."""
    tb = await setup(dut)
    d = dut
    n = 40
    plan = [(4 * random.randrange(0, 0x400), random.random() < 0.5, random.getrandbits(32)) for _ in range(n)]
    model = {}
    expect = []
    for a, we, v in plan:
        if we:
            model[a] = v
            expect.append(None)
        else:
            expect.append(model.get(a, 0))
    got = []
    idx = 0
    await RisingEdge(d.clk_i)
    await Timer(1, unit="ns")
    a, we, v = plan[0]
    d.req.value, d.addr.value, d.we.value, d.be.value, d.wdata.value = 1, a, int(we), 0xF, v
    for _ in range(4000):
        await FallingEdge(d.clk_i)
        if int(d.rvalid.value):
            got.append(int(d.rdata.value))
        gnt = int(d.gnt.value)
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")
        if gnt:
            idx += 1
            if idx < n:
                a, we, v = plan[idx]
                d.addr.value, d.we.value, d.wdata.value = a, int(we), v
            else:
                d.req.value = 0
        if len(got) == n:
            break
    assert len(got) == n and tb.gnts == n and tb.rvalids == n
    for (a, we, v), e, g in zip(plan, expect, got):
        if not we:
            assert g == e, f"đọc {a:#x}: {g:#x} != {e:#x}"
    tb.check()


@cocotb.test(timeout_time=800, timeout_unit="us")
async def test_ob5_slow_axi(dut):
    """OB5: mọi kênh AXI của RAM bị pause ngẫu nhiên: dữ liệu đúng, payload ổn định."""
    tb = await setup(dut)
    for ch in (tb.ram.write_if.aw_channel, tb.ram.write_if.w_channel, tb.ram.write_if.b_channel,
               tb.ram.read_if.ar_channel, tb.ram.read_if.r_channel):
        ch.set_pause_generator(itertools.cycle([random.random() < 0.5 for _ in range(32)]))
    ref = {}
    for _ in range(25):
        a = 4 * random.randrange(0, 0x1000)
        v = random.getrandbits(32)
        await tb.op(a, we=1, wdata=v)
        ref[a] = v
    for a, v in ref.items():
        rd, err = await tb.op(a)
        assert rd == v and not err
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_ob6_reset_midflight(dut):
    """OB6: reset giữa lúc đang truyền; sau reset không còn valid AXI, giao dịch mới chạy bình thường."""
    tb = await setup(dut)
    d = dut
    for ch in (tb.ram.write_if.aw_channel, tb.ram.read_if.ar_channel):
        ch.set_pause_generator(itertools.repeat(True))
    await RisingEdge(d.clk_i)
    await Timer(1, unit="ns")
    d.req.value, d.addr.value, d.we.value, d.be.value, d.wdata.value = 1, 0x100, 1, 0xF, 5
    await ClockCycles(d.clk_i, 6)
    assert int(d.m_axi_awvalid.value) == 1
    await tb.reset(cycles=4)
    for ch in (tb.ram.write_if.aw_channel, tb.ram.read_if.ar_channel):
        ch.set_pause_generator(itertools.repeat(False))
    await Timer(1, unit="ns")
    assert int(d.m_axi_awvalid.value) == 0 and int(d.m_axi_arvalid.value) == 0 and int(d.m_axi_wvalid.value) == 0
    _, err = await tb.op(0x200, we=1, wdata=0xAB)
    rd, err2 = await tb.op(0x200)
    assert rd == 0xAB and not err and not err2


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_ob7_fixed_fields(dut):
    """OB7: ID, len = 0, size = 2, INCR, prot cố định; địa chỉ AXI bằng địa chỉ OBI; wlast = 1."""
    tb = await setup(dut)
    d = dut
    seen = {"aw": 0, "ar": 0, "w": 0}

    async def watch():
        while True:
            await FallingEdge(d.clk_i)
            if int(d.m_axi_awvalid.value):
                seen["aw"] += 1
                assert int(d.m_axi_awid.value) == AXI_ID and int(d.m_axi_awlen.value) == 0
                assert int(d.m_axi_awsize.value) == 2 and int(d.m_axi_awburst.value) == 1
                assert int(d.m_axi_awprot.value) == ATTR_PROT and int(d.m_axi_awaddr.value) == 0x8888
            if int(d.m_axi_arvalid.value):
                seen["ar"] += 1
                assert int(d.m_axi_arid.value) == AXI_ID and int(d.m_axi_arlen.value) == 0
                assert int(d.m_axi_arsize.value) == 2 and int(d.m_axi_arburst.value) == 1
                assert int(d.m_axi_arprot.value) == ATTR_PROT and int(d.m_axi_araddr.value) == 0x8888
            if int(d.m_axi_wvalid.value):
                seen["w"] += 1
                assert int(d.m_axi_wlast.value) == 1

    cocotb.start_soon(watch())
    await tb.op(0x8888, we=1, wdata=3)
    await tb.op(0x8888)
    assert seen["aw"] and seen["ar"] and seen["w"]
    tb.check()
