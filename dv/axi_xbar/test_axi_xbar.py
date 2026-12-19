"""Testbench cocotb cho axi_xbar (D93, D96): BFM cocotbext-axi 0.1.28 (AxiMaster, AxiRam), wrapper cổng rời axi_xbar_tb.

Nhóm test (CLAUDE.md quy tắc 12): XB1 giải mã + DECERR · XB2 đơn lẻ mọi master → mọi slave · XB3 burst + SLVERR ·
XB4 công bằng round-robin · XB5 outstanding và thứ tự · XB6 backpressure ngẫu nhiên · XB7 nhiều ghi đồng thời ·
XB8 lưu lượng ngẫu nhiên so scoreboard · XB9 reset giữa giao dịch.
Monitor thứ tự (chạy ở mọi test): mỗi master chỉ có outstanding tới MỘT slave cho mỗi hướng, và tối đa MaxOutstanding.
Tham số lấy từ PARAM_<tên> do simflow xuất. Vùng slave j: [j << 24, +16 MB); AxiRam dùng địa chỉ % size.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge
from cocotbext.axi import AxiBus, AxiMaster, AxiRam
from cocotbext.axi.constants import AxiResp

M = int(os.environ.get("PARAM_NumMasters", "4"))
S = int(os.environ.get("PARAM_NumSlaves", "6"))
IW = int(os.environ.get("PARAM_IdWidth", "4"))
BURST = int(os.environ.get("PARAM_BurstEn", "1"))
MO = int(os.environ.get("PARAM_MaxOutstanding", "4"))
REGION = 1 << 24
UNMAPPED = 0x8000_0000          # ngoài mọi vùng (vùng lớn nhất kết thúc ở 0x0FFF_FFFF)
OKAY, SLVERR, DECERR = AxiResp.OKAY, AxiResp.SLVERR, AxiResp.DECERR


def sig(dut, name):
    return getattr(dut, name)


class XbarTb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.masters = [AxiMaster(AxiBus.from_prefix(dut, f"s{m}_axi"), dut.clk_i, dut.rst_ni,
                                  reset_active_level=False) for m in range(M)]
        self.rams = [AxiRam(AxiBus.from_prefix(dut, f"m{j}_axi"), dut.clk_i, dut.rst_ni,
                            reset_active_level=False, size=REGION) for j in range(S)]
        self.violations = []
        self.aw_seq = [[] for _ in range(S)]     # chỉ số master theo thứ tự AW bắt tay ở từng slave
        self.ar_seq = [[] for _ in range(S)]     # như trên cho AR
        self.out_w = [0] * M
        self.out_r = [0] * M
        self.tgt_w = [None] * M
        self.tgt_r = [None] * M
        self.mon = cocotb.start_soon(self._monitor())

    async def reset(self, cycles=5):
        d = self.dut
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, cycles)
        d.rst_ni.value = 1
        await ClockCycles(d.clk_i, 2)
        self.out_w, self.out_r = [0] * M, [0] * M
        self.tgt_w, self.tgt_r = [None] * M, [None] * M

    def rnd_id(self):
        return random.randrange(1 << IW)

    @staticmethod
    def addr(j, off):
        return (j << 24) + off

    def check(self):
        assert not self.violations, "vi phạm quy tắc thứ tự D93: " + "; ".join(self.violations[:5])

    def _hs(self, name):
        return int(sig(self.dut, name + "valid").value) and int(sig(self.dut, name + "ready").value)

    async def _monitor(self):
        d = self.dut
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                self.out_w, self.out_r = [0] * M, [0] * M
                self.tgt_w, self.tgt_r = [None] * M, [None] * M
                continue
            for m in range(M):
                p = f"s{m}_axi_"
                if self._hs(p + "aw"):
                    t = int(sig(d, p + "awaddr").value) >> 24
                    if self.out_w[m] > 0 and t != self.tgt_w[m]:
                        self.violations.append(f"master {m} ghi: slave {t} khi còn outstanding tới {self.tgt_w[m]}")
                    self.tgt_w[m] = t
                    self.out_w[m] += 1
                    if self.out_w[m] > MO:
                        self.violations.append(f"master {m}: {self.out_w[m]} ghi outstanding > MaxOutstanding {MO}")
                if self._hs(p + "b"):
                    self.out_w[m] -= 1
                if self._hs(p + "ar"):
                    t = int(sig(d, p + "araddr").value) >> 24
                    if self.out_r[m] > 0 and t != self.tgt_r[m]:
                        self.violations.append(f"master {m} đọc: slave {t} khi còn outstanding tới {self.tgt_r[m]}")
                    self.tgt_r[m] = t
                    self.out_r[m] += 1
                    if self.out_r[m] > MO:
                        self.violations.append(f"master {m}: {self.out_r[m]} đọc outstanding > MaxOutstanding {MO}")
                if self._hs(p + "r") and int(sig(d, p + "rlast").value):
                    self.out_r[m] -= 1
            for j in range(S):
                if self._hs(f"m{j}_axi_aw"):
                    self.aw_seq[j].append(int(sig(d, f"m{j}_axi_awid").value) >> IW)
                if self._hs(f"m{j}_axi_ar"):
                    self.ar_seq[j].append(int(sig(d, f"m{j}_axi_arid").value) >> IW)

    def set_pauses(self, p=0.3):
        """Pause ngẫu nhiên (backpressure) trên mọi kênh của mọi master và RAM."""
        def gen():
            return itertools.cycle([random.random() < p for _ in range(64)])
        for m in self.masters:
            for ch in (m.write_if.aw_channel, m.write_if.w_channel, m.write_if.b_channel,
                       m.read_if.ar_channel, m.read_if.r_channel):
                ch.set_pause_generator(gen())
        for r in self.rams:
            for ch in (r.write_if.aw_channel, r.write_if.w_channel, r.write_if.b_channel,
                       r.read_if.ar_channel, r.read_if.r_channel):
                ch.set_pause_generator(gen())


async def setup(dut):
    random.seed(int(os.environ.get("SEED", "11")))
    tb = XbarTb(dut)
    await tb.reset()
    return tb


def rand_bytes(n):
    return bytes(random.getrandbits(8) for _ in range(n))


async def roundtrip(tb, m, j, off, data):
    """Ghi rồi đọc lại qua master m tới slave j; trả (resp ghi, resp đọc, dữ liệu đọc)."""
    a = tb.addr(j, off)
    w = await tb.masters[m].write(a, data, awid=tb.rnd_id())
    r = await tb.masters[m].read(a, len(data), arid=tb.rnd_id())
    return w.resp, r.resp, bytes(r.data)


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_xb1_decode_decerr(dut):
    """XB1: biên đầu/cuối mọi vùng tới đúng slave; địa chỉ trống (kể cả ngay sau vùng cuối) trả DECERR."""
    tb = await setup(dut)
    for m in range(M):
        for j in range(S):
            for off in (0, REGION - 4):
                data = rand_bytes(4)
                wr, rr, got = await roundtrip(tb, m, j, off, data)
                assert wr == OKAY and rr == OKAY and got == data, (m, j, hex(off))
                assert bytes(tb.rams[j].read(off, 4)) == data, f"ghi không tới slave {j}"
        unmapped = [UNMAPPED, UNMAPPED + 0x1234 * 4]
        if S < 16:
            unmapped.append(S << 24)               # ngay sau vùng cuối
        for a in unmapped:
            w = await tb.masters[m].write(a, rand_bytes(4), awid=tb.rnd_id())
            assert w.resp == DECERR, f"master {m} ghi {a:#x}: {w.resp}"
            r = await tb.masters[m].read(a, 4, arid=tb.rnd_id())
            assert r.resp == DECERR and bytes(r.data) == bytes(4), f"master {m} đọc {a:#x}: {r.resp}"
    tb.check()


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_xb2_single_all_pairs(dut):
    """XB2: giao dịch đơn từ mọi master tới mọi slave, đọc lại đúng và đúng chỗ."""
    tb = await setup(dut)
    for m in range(M):
        for j in range(S):
            data = rand_bytes(4)
            off = 0x1000 * (m + 1) + 4 * j
            before = [bytes(tb.rams[k].read(off, 4)) for k in range(S)]
            wr, rr, got = await roundtrip(tb, m, j, off, data)
            assert (wr, rr, got) == (OKAY, OKAY, data), (m, j)
            for k in range(S):                     # chỉ slave j đổi; các slave khác giữ nguyên (không rò)
                after = bytes(tb.rams[k].read(off, 4))
                assert after == (data if k == j else before[k]), f"master {m} → slave {j}: slave {k} sai"
    tb.check()


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_xb3_burst(dut):
    """XB3: burst 16 và 256 beat (len 15, 255), không thẳng hàng; BurstEn = 0 thì burst trả SLVERR, đơn lẻ vẫn OK."""
    tb = await setup(dut)
    for m in sorted({0, M - 1}):
        j = S - 1 if m else 0
        for nbytes, off in [(4, 0x40), (64, 0x100), (1024, 0x1000), (33, 0x2001)]:
            data = rand_bytes(nbytes)
            a = tb.addr(j, off)
            w = await tb.masters[m].write(a, data, awid=tb.rnd_id())
            r = await tb.masters[m].read(a, nbytes, arid=tb.rnd_id())
            single = nbytes <= 4
            if BURST or single:
                assert w.resp == OKAY and r.resp == OKAY and bytes(r.data) == data, (m, nbytes)
                assert bytes(tb.rams[j].read(off, nbytes)) == data
            else:
                assert w.resp == SLVERR and r.resp == SLVERR, (m, nbytes, w.resp, r.resp)
                assert bytes(tb.rams[j].read(off, nbytes)) != data, "burst bị từ chối nhưng vẫn ghi vào slave"
                assert bytes(r.data) == bytes(nbytes)
    tb.check()


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_xb4_round_robin_fair(dut):
    """XB4: mọi master cùng ghi, rồi cùng đọc liên tục từ slave 0: mỗi master đủ số lần; mọi cửa sổ M lần cấp không ai quá 2."""
    if M < 2:
        return
    tb = await setup(dut)
    k = 24
    for name, seq in (("AW", tb.aw_seq[0]), ("AR", tb.ar_seq[0])):
        tasks = []
        for m in range(M):
            for i in range(k):
                a = tb.addr(0, 0x100 * m + 4 * i)
                if name == "AW":
                    tasks.append(cocotb.start_soon(tb.masters[m].write(a, rand_bytes(4), awid=tb.rnd_id())))
                else:
                    tasks.append(cocotb.start_soon(tb.masters[m].read(a, 4, arid=tb.rnd_id())))
        for t in tasks:
            await t
        assert [seq.count(m) for m in range(M)] == [k] * M, (name, [seq.count(m) for m in range(M)])
        for i in range(0, (k - 4) * M):
            win = seq[i:i + M]
            assert max(win.count(m) for m in range(M)) <= 2, f"{name} cửa sổ {i}: {win}"
    tb.check()


@cocotb.test(timeout_time=500, timeout_unit="us")
async def test_xb5_outstanding_order(dut):
    """XB5: một master đọc/ghi song song tới nhiều slave: không deadlock, dữ liệu đúng, monitor thứ tự không báo lỗi.

    Kênh B và R của RAM bị giữ chậm (pause 8/9 cycle) để master dồn đủ MaxOutstanding giao dịch và crossbar phải chặn.
    """
    tb = await setup(dut)
    for r in tb.rams:
        r.write_if.b_channel.set_pause_generator(itertools.cycle([True] * 8 + [False]))
        r.read_if.r_channel.set_pause_generator(itertools.cycle([True] * 8 + [False]))
    for m in range(M):
        jobs = []
        want = {}
        same = m % S                                    # pha A: dồn MO + 2 ghi vào cùng một slave
        for i in range(3 * MO + 2):
            j = same if i < MO + 2 else random.randrange(S)    # pha B: ngẫu nhiên
            off = 0x8000 + 0x40 * i
            data = rand_bytes(8 if BURST else 4)
            want[(j, off)] = data
            jobs.append(cocotb.start_soon(tb.masters[m].write(tb.addr(j, off), data, awid=tb.rnd_id())))
        for t in jobs:
            assert (await t).resp == OKAY
        rjobs = {}
        for (j, off), data in want.items():
            rjobs[(j, off)] = cocotb.start_soon(tb.masters[m].read(tb.addr(j, off), len(data), arid=tb.rnd_id()))
        for key, t in rjobs.items():
            r = await t
            assert r.resp == OKAY and bytes(r.data) == want[key], (m, key)
    tb.check()


@cocotb.test(timeout_time=1000, timeout_unit="us")
async def test_xb6_backpressure(dut):
    """XB6: pause ngẫu nhiên 30% trên mọi kênh của mọi master và slave, lưu lượng ngẫu nhiên, không mất dữ liệu."""
    tb = await setup(dut)
    tb.set_pauses(0.3)
    await run_random_traffic(tb, ops=12)
    tb.check()


@cocotb.test(timeout_time=1000, timeout_unit="us")
async def test_xb7_concurrent_writes(dut):
    """XB7: mọi master ghi đồng thời burst 16 từ vào cùng một slave và vào slave riêng, dữ liệu không lẫn."""
    tb = await setup(dut)
    wants = {}
    tasks = []
    for m in range(M):
        for j in sorted({0, m % S}):
            off = 0x10000 * (m + 1) + 0x400 * j
            data = rand_bytes(64)
            wants[(m, j)] = (off, data)
            tasks.append(cocotb.start_soon(tb.masters[m].write(tb.addr(j, off), data, awid=tb.rnd_id())))
    for t in tasks:
        assert (await t).resp == (OKAY if BURST else SLVERR)
    if BURST:
        for (m, j), (off, data) in wants.items():
            assert bytes(tb.rams[j].read(off, 64)) == data, (m, j)
    tb.check()


async def run_random_traffic(tb, ops):
    """Mỗi master ops giao dịch ngẫu nhiên vào cửa sổ riêng của mình; so scoreboard; ~10% tới địa chỉ trống."""
    model = {}

    async def worker(m):
        base = 0x4000 * m
        for _ in range(ops):
            if random.random() < 0.1:
                a = UNMAPPED + 4 * random.randrange(1024)
                if random.random() < 0.5:
                    r = await tb.masters[m].write(a, rand_bytes(4), awid=tb.rnd_id())
                else:
                    r = await tb.masters[m].read(a, 4, arid=tb.rnd_id())
                assert r.resp == DECERR, (m, hex(a), r.resp)
                continue
            j = random.randrange(S)
            n = random.choice([4, 8, 16, 32, 64] if BURST else [4])
            off = base + 4 * random.randrange(0, 0x3000 // 4 - n // 4)
            a = tb.addr(j, off)
            if random.random() < 0.6:
                data = rand_bytes(n)
                w = await tb.masters[m].write(a, data, awid=tb.rnd_id())
                assert w.resp == OKAY, (m, j, hex(off), w.resp)
                for i, b in enumerate(data):
                    model[(j, off + i)] = b
            else:
                r = await tb.masters[m].read(a, n, arid=tb.rnd_id())
                assert r.resp == OKAY
                exp = bytes(model.get((j, off + i), 0) for i in range(n))
                assert bytes(r.data) == exp, (m, j, hex(off))

    await_list = [cocotb.start_soon(worker(m)) for m in range(M)]
    for t in await_list:
        await t
    for (j, o), b in model.items():
        assert tb.rams[j].read(o, 1)[0] == b, (j, hex(o))


@cocotb.test(timeout_time=2000, timeout_unit="us")
async def test_xb8_random_scoreboard(dut):
    """XB8: lưu lượng ngẫu nhiên dài từ mọi master, đọc lại đúng so với scoreboard và nội dung RAM."""
    tb = await setup(dut)
    await run_random_traffic(tb, ops=40)
    tb.check()


@cocotb.test(timeout_time=1000, timeout_unit="us")
async def test_xb9_reset_midflight(dut):
    """XB9: reset giữa lúc đang truyền; sau reset crossbar dùng lại bình thường (không treo, không còn trạng thái cũ)."""
    tb = await setup(dut)
    tasks = []
    for m in range(M):
        for i in range(4):
            j = random.randrange(S)
            tasks.append(cocotb.start_soon(tb.masters[m].write(tb.addr(j, 0x20000 + 0x100 * i),
                                                               rand_bytes(64 if BURST else 4), awid=tb.rnd_id())))
            tasks.append(cocotb.start_soon(tb.masters[m].read(tb.addr(j, 0x30000 + 0x100 * i), 16 if BURST else 4,
                                                              arid=tb.rnd_id())))
    await ClockCycles(dut.clk_i, 12)
    await tb.reset(cycles=6)
    for t in tasks:
        t.cancel()
    await ClockCycles(dut.clk_i, 4)
    for m in range(M):
        j = m % S
        data = rand_bytes(4)
        wr, rr, got = await roundtrip(tb, m, j, 0x50000 + 4 * m, data)
        assert (wr, rr, got) == (OKAY, OKAY, data), (m, wr, rr)
    tb.check()
