"""Testbench cocotb cho prim_fifo_sync (FIFO đồng bộ FWFT, valid/ready, clr đồng bộ).

Mô hình tham chiếu theo từng cycle (lấy mẫu ở cạnh xuống, trước cạnh lên có bắt tay):
  - depth_o = số phần tử thật; wready_o = (depth < Depth)
  - rvalid_o = (có phần tử) và (phần tử đầu đã ghi cách đây >= 2 cycle)  — độ trễ ghi→đọc chính xác
  - rdata_o = phần tử đầu khi rvalid_o = 1
  - clr_i: xóa hết, ưu tiên hơn ghi/đọc cùng cycle
Tham số Width/Depth lấy từ PARAM_Width / PARAM_Depth do simflow xuất.
"""
import os
import random
from collections import deque

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

WIDTH = int(os.environ.get("PARAM_Width", "32"))
DEPTH = int(os.environ.get("PARAM_Depth", "16"))
MASK = (1 << WIDTH) - 1


class FifoTb:
    def __init__(self, dut):
        self.dut = dut
        self.q = deque()          # (dữ liệu, cycle ghi)
        self.n = 0                # chỉ số cycle (đếm ở cạnh xuống)
        self.pushed = 0
        self.popped = 0
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())

    async def reset(self):
        d = self.dut
        d.wvalid_i.value = 0
        d.wdata_i.value = 0
        d.rready_i.value = 0
        d.clr_i.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        self.q.clear()

    async def cycle(self, wvalid=0, wdata=0, rready=0, clr=0):
        """Một cycle: lấy mẫu và kiểm ở cạnh xuống, lái đầu vào, mô hình cập nhật cho cạnh lên kế tiếp."""
        d = self.dut
        await FallingEdge(d.clk_i)
        self.n += 1
        depth, wready, rvalid = int(d.depth_o.value), int(d.wready_o.value), int(d.rvalid_o.value)
        assert depth == len(self.q), f"depth_o={depth}, mô hình={len(self.q)}"
        assert wready == int(len(self.q) < DEPTH), f"wready_o={wready} với {len(self.q)}/{DEPTH} phần tử"
        want_valid = bool(self.q) and (self.n - self.q[0][1] >= 2)
        assert rvalid == int(want_valid), f"rvalid_o={rvalid}, mong đợi {int(want_valid)} (cycle {self.n})"
        if rvalid:
            got = int(d.rdata_o.value)
            assert got == self.q[0][0], f"rdata_o={got:#x}, đầu hàng đợi={self.q[0][0]:#x}"
        d.wvalid_i.value, d.wdata_i.value = wvalid, wdata & MASK
        d.rready_i.value, d.clr_i.value = rready, clr
        if clr:
            self.q.clear()
            return
        if rvalid and rready:
            self.q.popleft()
            self.popped += 1
        if wvalid and wready:
            self.q.append((wdata & MASK, self.n))
            self.pushed += 1


@cocotb.test()
async def test_reset_state(dut):
    """Sau reset: rỗng, nhận được ghi, không có rvalid."""
    tb = FifoTb(dut)
    await tb.reset()
    for _ in range(4):
        await tb.cycle()
    assert int(dut.rvalid_o.value) == 0 and int(dut.wready_o.value) == 1 and int(dut.depth_o.value) == 0


@cocotb.test()
async def test_fill_drain_full(dut):
    """Ghi đầy: wready hạ, ghi thêm bị bỏ, đọc ra đủ và đúng thứ tự."""
    tb = FifoTb(dut)
    await tb.reset()
    data = [random.getrandbits(WIDTH) for _ in range(DEPTH)]
    for v in data:
        await tb.cycle(wvalid=1, wdata=v)
    for _ in range(5):                                   # đầy: ghi thêm phải bị bỏ
        await tb.cycle(wvalid=1, wdata=random.getrandbits(WIDTH))
    assert len(tb.q) == DEPTH
    for _ in range(DEPTH + 4):
        await tb.cycle(rready=1)
    assert tb.popped == DEPTH and not tb.q


@cocotb.test()
async def test_random_vs_model(dut):
    """Ghi/đọc/xóa ngẫu nhiên theo nhiều chế độ tải (đầy, rỗng, cân bằng), so mô hình từng cycle."""
    random.seed(int(os.environ.get("SEED", "5")))
    tb = FifoTb(dut)
    await tb.reset()
    phases = [(0.9, 0.2), (0.2, 0.9), (0.5, 0.5), (1.0, 1.0), (0.05, 0.05), (0.7, 0.7)]
    for pw, pr in phases:
        for _ in range(4000):
            await tb.cycle(wvalid=int(random.random() < pw), wdata=random.getrandbits(WIDTH),
                           rready=int(random.random() < pr), clr=int(random.random() < 0.002))
    assert tb.pushed > 1000 and tb.popped > 1000


@cocotb.test()
async def test_clear(dut):
    """clr_i: xóa khi đầy, xóa cùng cycle với ghi (lần ghi bị bỏ), dùng được ngay sau khi xóa."""
    tb = FifoTb(dut)
    await tb.reset()
    for _ in range(DEPTH):
        await tb.cycle(wvalid=1, wdata=random.getrandbits(WIDTH))
    await tb.cycle(wvalid=1, wdata=0x5A & MASK, clr=1)
    for _ in range(3):
        await tb.cycle()
    assert int(dut.depth_o.value) == 0 and int(dut.rvalid_o.value) == 0
    v = random.getrandbits(WIDTH)
    await tb.cycle(wvalid=1, wdata=v)
    for _ in range(4):
        await tb.cycle(rready=1)
    assert tb.popped == 1


@cocotb.test()
async def test_full_rate(dut):
    """Thông lượng 1 phần tử/cycle liên tục, không có bong bóng sau khi đường ống đầy."""
    if DEPTH < 8:
        return
    tb = FifoTb(dut)
    await tb.reset()
    n = 600
    for i in range(n):
        await tb.cycle(wvalid=1, wdata=i, rready=1)
    assert tb.pushed == n and tb.popped >= n - 3, (tb.pushed, tb.popped)
