"""Testbench cocotb cho prim_arb_rr (round-robin, lock, ack).

Mô hình tham chiếu: last (reset N-1); mỗi cycle tính cấp quyền tổ hợp từ req/lock/last rồi so với DUT;
nếu ack && vld thì last <- bên thắng. N lấy từ PARAM_N do simflow xuất.
"""
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

N = int(os.environ.get("PARAM_N", "4"))


class ArbTb:
    def __init__(self, dut):
        self.dut = dut
        self.last = N - 1
        self.grants = [0] * N          # số lần ack theo bên
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())

    async def reset(self):
        d = self.dut
        d.req_i.value, d.lock_i.value, d.ack_i.value = 0, 0, 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        self.last = N - 1

    def expect(self, req, lock):
        """(gnt_bitmask, idx, vld) của mô hình."""
        if lock:
            return ((1 << self.last, self.last, 1) if (req >> self.last) & 1 else (0, 0, 0))
        for i in range(N):
            k = (self.last + 1 + i) % N
            if (req >> k) & 1:
                return 1 << k, k, 1
        return 0, 0, 0

    async def cycle(self, req=0, lock=0, ack=0):
        """Lái đầu vào ở cạnh xuống, đợi tổ hợp ổn định rồi kiểm đầu ra; cạnh lên kế tiếp chốt last."""
        d = self.dut
        await FallingEdge(d.clk_i)
        d.req_i.value, d.lock_i.value, d.ack_i.value = req, lock, ack
        await cocotb.triggers.Timer(1, "ns")
        g, i, v = self.expect(req, lock)
        assert int(d.vld_o.value) == v, f"vld_o={int(d.vld_o.value)}, mong đợi {v} (req={req:#x} lock={lock} last={self.last})"
        assert int(d.gnt_o.value) == g, f"gnt_o={int(d.gnt_o.value):#x}, mong đợi {g:#x} (req={req:#x} lock={lock} last={self.last})"
        if v:
            assert int(d.idx_o.value) == i, f"idx_o={int(d.idx_o.value)}, mong đợi {i}"
        if ack and v:
            self.last = i
            self.grants[i] += 1
        return g, i, v


@cocotb.test()
async def test_reset_state(dut):
    """Sau reset không yêu cầu thì không cấp; yêu cầu đầu tiên của mọi bên bắt đầu từ bên 0."""
    tb = ArbTb(dut)
    await tb.reset()
    g, _, v = await tb.cycle()
    assert v == 0 and g == 0
    _, i, v = await tb.cycle(req=(1 << N) - 1)
    assert v == 1 and i == 0


@cocotb.test()
async def test_single_requester(dut):
    """Mỗi bên yêu cầu một mình đều được cấp, có và không ack."""
    tb = ArbTb(dut)
    await tb.reset()
    for k in range(N):
        for ack in (0, 1):
            g, i, v = await tb.cycle(req=1 << k, ack=ack)
            assert v == 1 and i == k and g == 1 << k


@cocotb.test()
async def test_fair_all_request(dut):
    """Mọi bên yêu cầu liên tục, ack mỗi cycle: thứ tự 0,1,…,N-1 lặp lại; mỗi bên đúng 1/N."""
    tb = ArbTb(dut)
    await tb.reset()
    rounds = 6
    seq = []
    for _ in range(rounds * N):
        _, i, _ = await tb.cycle(req=(1 << N) - 1, ack=1)
        seq.append(i)
    assert seq == [k % N for k in range(rounds * N)], seq
    assert all(c == rounds for c in tb.grants), tb.grants


@cocotb.test()
async def test_no_ack_no_advance(dut):
    """Không ack thì thứ tự ưu tiên không tiến: cùng tập yêu cầu cho cùng kết quả nhiều cycle."""
    tb = ArbTb(dut)
    await tb.reset()
    first = None
    for _ in range(5):
        _, i, _ = await tb.cycle(req=(1 << N) - 1, ack=0)
        first = i if first is None else first
        assert i == first


@cocotb.test()
async def test_lock(dut):
    """lock_i giữ quyền cho bên thắng gần nhất dù bên khác yêu cầu; bên đó hạ req thì không ai được cấp."""
    tb = ArbTb(dut)
    await tb.reset()
    full = (1 << N) - 1
    _, owner, _ = await tb.cycle(req=full, ack=1)          # cấp và ack: owner = last
    for _ in range(4):
        _, i, v = await tb.cycle(req=full, lock=1, ack=1)  # khóa: vẫn owner
        assert v == 1 and i == owner
    g, _, v = await tb.cycle(req=full & ~(1 << owner), lock=1, ack=1)
    assert v == 0 and g == 0                               # owner hạ req: không ai được cấp
    _, i, v = await tb.cycle(req=full, lock=0, ack=1)      # hết khóa: lượt kế tiếp sau owner
    assert v == 1 and i == (owner + 1) % N


@cocotb.test()
async def test_no_starvation(dut):
    """Bên 0 yêu cầu liên tục giữa tải ngẫu nhiên của các bên khác: không chờ quá N - 1 lần cấp."""
    random.seed(int(os.environ.get("SEED", "7")))
    tb = ArbTb(dut)
    await tb.reset()
    waited = 0
    for _ in range(3000):
        req = (random.getrandbits(N) | 1)
        _, i, _ = await tb.cycle(req=req, ack=1)
        if i == 0:
            waited = 0
        else:
            waited += 1
            assert waited <= N - 1, f"bên 0 đã bị bỏ qua {waited} lần liên tiếp"


@cocotb.test()
async def test_random_vs_model(dut):
    """req/lock/ack ngẫu nhiên nhiều chế độ tải, so mô hình từng cycle."""
    random.seed(int(os.environ.get("SEED", "5")))
    tb = ArbTb(dut)
    await tb.reset()
    for pr, pl, pa in [(0.9, 0.0, 1.0), (0.5, 0.3, 0.7), (0.2, 0.5, 0.5), (1.0, 0.1, 0.9), (0.05, 0.2, 0.5)]:
        for _ in range(3000):
            req = sum(int(random.random() < pr) << b for b in range(N))
            await tb.cycle(req=req, lock=int(random.random() < pl), ack=int(random.random() < pa))
    assert sum(tb.grants) > 1000
