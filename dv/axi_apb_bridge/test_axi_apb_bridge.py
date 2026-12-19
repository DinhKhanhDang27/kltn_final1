"""Testbench cocotb cho axi_apb_bridge (D95): AxiMaster (cocotbext-axi, D96) → cầu → mô hình APB slave tự viết.

Nhóm test: BR1 đơn lẻ ghi/đọc · BR2 byte strobe · BR3 pslverr → SLVERR · BR4 burst bị từ chối (không truy cập APB) ·
BR5 wait state APB ngẫu nhiên + kiểm giao thức APB · BR6 đọc/ghi đồng thời · BR7 backpressure AXI · BR8 reset giữa giao dịch.
Mô hình APB slave: bộ nhớ từng word; địa chỉ có bit 20 = 1 trả pslverr (không đổi bộ nhớ); số cycle chờ ngẫu nhiên;
kiểm giao thức: setup rồi access, paddr/pwrite/pwdata/pstrb ổn định, pstrb = 0 khi đọc, psel = 0 khi rảnh.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge
from cocotbext.axi import AxiBus, AxiMaster
from cocotbext.axi.constants import AxiResp

IW = int(os.environ.get("PARAM_IdWidth", "4"))
OKAY, SLVERR = AxiResp.OKAY, AxiResp.SLVERR
ERR_BIT = 1 << 20


class ApbModel:
    def __init__(self, dut, max_wait=0):
        self.dut = dut
        self.mem = {}                 # địa chỉ word -> giá trị 32 bit
        self.max_wait = max_wait
        self.accesses = 0             # số lần truy cập hoàn tất
        self.log = []                 # (pwrite, addr, data, strb, err)
        self.violations = []
        self.proc = cocotb.start_soon(self._run())

    async def _run(self):
        d = self.dut
        d.apb_pready.value, d.apb_prdata.value, d.apb_pslverr.value = 0, 0, 0
        prev_setup = None
        wait_left = 0
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                prev_setup, wait_left = None, 0
                d.apb_pready.value = 0
                continue
            psel, pen = int(d.apb_psel.value), int(d.apb_penable.value)
            pwrite = int(d.apb_pwrite.value)
            addr, wdata, strb = int(d.apb_paddr.value), int(d.apb_pwdata.value), int(d.apb_pstrb.value)
            d.apb_pready.value = 0
            d.apb_pslverr.value = 0
            if not pwrite and psel and strb != 0:
                self.violations.append(f"pstrb = {strb:#x} khi đọc")
            if psel and not pen:
                prev_setup = (pwrite, addr, wdata, strb, int(d.apb_pprot.value))
                wait_left = random.randint(0, self.max_wait)
            elif psel and pen:
                if prev_setup is None:
                    self.violations.append("penable = 1 không có pha setup trước")
                    continue
                if prev_setup != (pwrite, addr, wdata, strb, int(d.apb_pprot.value)):
                    self.violations.append("tín hiệu APB đổi giữa pha setup và access")
                if wait_left > 0:
                    wait_left -= 1
                    continue
                err = bool(addr & ERR_BIT)
                w = addr & ~3
                data = self.mem.get(w, 0)
                if pwrite and not err:
                    for b in range(4):
                        if (strb >> b) & 1:
                            data = (data & ~(0xFF << 8 * b)) | (((wdata >> 8 * b) & 0xFF) << 8 * b)
                    self.mem[w] = data
                d.apb_pready.value = 1
                d.apb_pslverr.value = int(err)
                d.apb_prdata.value = 0 if (pwrite or err) else data
                self.accesses += 1
                self.log.append((pwrite, addr, wdata, strb, err, int(d.apb_pprot.value)))
                prev_setup = None
            else:
                prev_setup = None


class Tb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.axi = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False)

    async def reset(self, cycles=4):
        self.dut.rst_ni.value = 0
        await ClockCycles(self.dut.clk_i, cycles)
        self.dut.rst_ni.value = 1
        await ClockCycles(self.dut.clk_i, 2)

    def rid(self):
        return random.randrange(1 << IW)

    async def wr(self, a, data, prot=2):
        return await self.axi.write(a, data, awid=self.rid(), prot=prot)

    async def rd(self, a, n=4, prot=2):
        return await self.axi.read(a, n, arid=self.rid(), prot=prot)


async def setup(dut, max_wait=0):
    random.seed(int(os.environ.get("SEED", "13")))
    tb = Tb(dut)
    await tb.reset()
    return tb, ApbModel(dut, max_wait)


def word(n):
    return n.to_bytes(4, "little")


@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_br1_single_rw(dut):
    """BR1: ghi rồi đọc lại nhiều địa chỉ ngẫu nhiên; ID trả đúng."""
    tb, apb = await setup(dut)
    ref = {}
    for _ in range(40):
        a = 4 * random.randrange(0, 0x4000)
        v = random.getrandbits(32)
        w = await tb.wr(a, word(v))
        assert w.resp == OKAY
        ref[a] = v
    for a, v in ref.items():
        r = await tb.rd(a)
        assert r.resp == OKAY and int.from_bytes(r.data, "little") == v, hex(a)
        assert apb.mem[a] == v
    assert not apb.violations, apb.violations


@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_br2_byte_strobes(dut):
    """BR2: ghi 1, 2, 3 byte ở các lệch khác nhau; pstrb tới APB đúng, bộ nhớ chỉ đổi các byte đó."""
    tb, apb = await setup(dut)
    base = 0x1000
    await tb.wr(base, word(0xAABBCCDD))
    for off, n in [(0, 1), (1, 1), (2, 2), (1, 2), (3, 1), (0, 3), (1, 3)]:
        data = bytes(random.getrandbits(8) for _ in range(n))
        before = bytearray(word(apb.mem[base]))
        await tb.wr(base + off, data)
        before[off:off + n] = data
        assert word(apb.mem[base]) == bytes(before), (off, n)
        assert apb.log[-1][3] == ((1 << n) - 1) << off, f"pstrb sai ở off={off} n={n}: {apb.log[-1][3]:#x}"
    r = await tb.rd(base)
    assert bytes(r.data) == word(apb.mem[base])
    for prot in (0, 1, 5, 7):                    # pprot lấy từ awprot / arprot
        await tb.wr(base + 8, word(prot), prot=prot)
        assert apb.log[-1][5] == prot, f"pprot ghi {apb.log[-1][5]} != {prot}"
        await tb.rd(base + 8, prot=prot)
        assert apb.log[-1][5] == prot, f"pprot đọc {apb.log[-1][5]} != {prot}"
    assert not apb.violations, apb.violations


@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_br3_slave_error(dut):
    """BR3: pslverr → SLVERR trên B và R; bộ nhớ không đổi; giao dịch sau đó vẫn chạy."""
    tb, apb = await setup(dut)
    a = ERR_BIT + 0x40
    w = await tb.wr(a, word(0x12345678))
    assert w.resp == SLVERR
    assert (a & ~3) not in apb.mem
    r = await tb.rd(a)
    assert r.resp == SLVERR and bytes(r.data) == bytes(4)
    w = await tb.wr(0x40, word(7))
    r = await tb.rd(0x40)
    assert w.resp == OKAY and r.resp == OKAY and int.from_bytes(r.data, "little") == 7


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_br4_burst_rejected(dut):
    """BR4: burst ghi/đọc (len 3, 15, 255) trả SLVERR, đủ beat, KHÔNG truy cập APB; sau đó giao dịch đơn vẫn chạy."""
    tb, apb = await setup(dut)
    await tb.wr(0x3000, word(0xDEADBEEF))
    assert int.from_bytes((await tb.rd(0x3000)).data, "little") == 0xDEADBEEF   # làm rdata nội bộ khác 0
    before = apb.accesses
    for nbytes in (16, 64, 1024):
        w = await tb.wr(0x2000, bytes(random.getrandbits(8) for _ in range(nbytes)))
        assert w.resp == SLVERR, nbytes
        r = await tb.rd(0x2000, nbytes)
        assert r.resp == SLVERR and bytes(r.data) == bytes(nbytes), nbytes
    assert apb.accesses == before, "burst không được truy cập APB"
    w = await tb.wr(0x2000, word(99))
    r = await tb.rd(0x2000)
    assert w.resp == OKAY and int.from_bytes(r.data, "little") == 99


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_br5_wait_states(dut):
    """BR5: pready chậm 0…6 cycle ngẫu nhiên; dữ liệu đúng; không vi phạm giao thức APB."""
    tb, apb = await setup(dut, max_wait=6)
    ref = {}
    for _ in range(30):
        a = 4 * random.randrange(0, 0x1000)
        v = random.getrandbits(32)
        assert (await tb.wr(a, word(v))).resp == OKAY
        ref[a] = v
    for a, v in ref.items():
        r = await tb.rd(a)
        assert int.from_bytes(r.data, "little") == v
    assert not apb.violations, apb.violations


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_br6_concurrent_rw(dut):
    """BR6: nhiều ghi và đọc đồng thời (vùng ghi và vùng đọc tách nhau); cả hai bên đều được phục vụ."""
    tb, apb = await setup(dut, max_wait=2)
    for i in range(16):
        apb.mem[0x8000 + 4 * i] = 0x1000 + i
    wr_tasks = [cocotb.start_soon(tb.wr(0x4000 + 4 * i, word(0x5000 + i))) for i in range(16)]
    rd_tasks = [cocotb.start_soon(tb.rd(0x8000 + 4 * i)) for i in range(16)]
    for t in wr_tasks:
        assert (await t).resp == OKAY
    for i, t in enumerate(rd_tasks):
        r = await t
        assert r.resp == OKAY and int.from_bytes(r.data, "little") == 0x1000 + i
    for i in range(16):
        assert apb.mem[0x4000 + 4 * i] == 0x5000 + i
    # luân phiên: trong 32 truy cập đầu không có bên nào chiếm quá 3 lượt liên tiếp khi cả hai cùng chờ
    seq = [e[0] for e in apb.log[:24]]
    run = max(len(list(g)) for _, g in itertools.groupby(seq))
    assert run <= 3, f"một hướng chiếm {run} lượt liên tiếp: {seq}"
    assert not apb.violations, apb.violations


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_br7_axi_backpressure(dut):
    """BR7: AXI pause ngẫu nhiên trên mọi kênh của master; dữ liệu đúng."""
    tb, apb = await setup(dut, max_wait=1)
    for ch in (tb.axi.write_if.aw_channel, tb.axi.write_if.w_channel, tb.axi.write_if.b_channel,
               tb.axi.read_if.ar_channel, tb.axi.read_if.r_channel):
        ch.set_pause_generator(itertools.cycle([random.random() < 0.4 for _ in range(32)]))
    ref = {}
    for _ in range(25):
        a = 4 * random.randrange(0, 0x1000)
        v = random.getrandbits(32)
        assert (await tb.wr(a, word(v))).resp == OKAY
        ref[a] = v
    for a, v in ref.items():
        r = await tb.rd(a)
        assert int.from_bytes(r.data, "little") == v
    assert not apb.violations, apb.violations


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_br8_reset_midflight(dut):
    """BR8: reset giữa lúc đang truyền; sau reset cầu dùng lại bình thường; APB về nghỉ (psel = 0)."""
    tb, apb = await setup(dut, max_wait=4)
    tasks = [cocotb.start_soon(tb.wr(0x100 + 4 * i, word(i))) for i in range(6)]
    tasks += [cocotb.start_soon(tb.rd(0x100 + 4 * i)) for i in range(6)]
    await ClockCycles(dut.clk_i, 9)
    await tb.reset(cycles=5)
    for t in tasks:
        t.cancel()
    await ClockCycles(dut.clk_i, 3)
    assert int(dut.apb_psel.value) == 0 and int(dut.s_axi_bvalid.value) == 0 and int(dut.s_axi_rvalid.value) == 0
    w = await tb.wr(0x700, word(0xCAFEF00D))
    r = await tb.rd(0x700)
    assert w.resp == OKAY and r.resp == OKAY and int.from_bytes(r.data, "little") == 0xCAFEF00D
