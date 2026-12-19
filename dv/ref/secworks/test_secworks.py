"""Đo số cycle/block của secworks sha256_core khi dữ liệu liên tục (điều khiển init/next nhanh nhất có thể).
Digest được kiểm với hashlib. Chỉ dùng để lấy số liệu so sánh."""
import hashlib, os, sys
from pathlib import Path
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, ClockCycles
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "common"))
import sha256_model as M

async def wait_ready(dut):
    while True:
        await ReadOnly()
        if dut.ready.value == 1:
            return
        await RisingEdge(dut.clk)

async def run(dut, msg):
    """Driver nhanh nhất: giữ init/next ở mức 1, đổi sang block kế tiếp ngay khi lõi nhận (ready xuống 0)."""
    blks = M.blocks(msg)
    await RisingEdge(dut.clk)
    await wait_ready(dut)
    await RisingEdge(dut.clk)
    t0 = cocotb.utils.get_sim_time("ns")
    for i, b in enumerate(blks):
        dut.block.value = int.from_bytes(b, "big")
        dut.init.value = 1 if i == 0 else 0
        dut.next.value = 0 if i == 0 else 1
        while True:                      # chờ cạnh clock mà lõi nhận lệnh (ready đang = 1)
            await ReadOnly()
            took = dut.ready.value == 1
            await RisingEdge(dut.clk)
            if took:
                break
        dut.init.value = 0
        dut.next.value = 0
    await RisingEdge(dut.clk)
    await wait_ready(dut)
    cyc = int((cocotb.utils.get_sim_time("ns") - t0) / 10)
    return int(dut.digest.value).to_bytes(32, "big"), cyc, len(blks)

@cocotb.test()
async def measure(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.init.value = 0; dut.next.value = 0; dut.mode.value = 1; dut.block.value = 0
    dut.reset_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.reset_n.value = 1
    res = {}
    for nblk in (4, 20):
        m = os.urandom(64 * nblk)
        d, cyc, n = await run(dut, m)
        assert d == hashlib.sha256(m).digest()
        res[nblk] = cyc
        dut._log.info("%d block dữ liệu: %d cycle", nblk, cyc)
    dut._log.info("secworks sha256_core (dữ liệu liên tục): %.1f cycle/block", (res[20] - res[4]) / 16)
