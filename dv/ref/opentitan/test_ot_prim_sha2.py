"""Đo số cycle/block của OpenTitan prim_sha2 (MultimodeEn=0, SHA-256), bản đã chuyển sang Verilog
bằng sv2v (fpga/de0-nano/synth_compare/conv/ot_sha2_mm*.v), chọn bằng make MM=0|1. Chỉ dùng để lấy số liệu so sánh.
Digest được kiểm với hashlib, đảm bảo đã điều khiển engine đúng cách trước khi đo."""
import hashlib, os
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, ClockCycles

async def run_msg(dut, msg):
    words = [int.from_bytes(msg[i:i+4], "big") for i in range(0, len(msg), 4)]
    dut.message_length_i.value = len(msg) * 8
    dut.hash_start_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.hash_start_i.value = 0
    t0 = cocotb.utils.get_sim_time("ns")
    i = 0
    while i < len(words):
        dut.fifo_rvalid_i.value = 1
        dut.fifo_rdata_i.value = (words[i] << 8) | 0xFF   # {data[63:0], mask[7:0]}, word 32 bit ở nửa dưới
        await ReadOnly()
        rdy = dut.fifo_rready_o.value == 1
        await RisingEdge(dut.clk_i)
        if rdy:
            i += 1
    dut.fifo_rvalid_i.value = 0
    dut.hash_process_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.hash_process_i.value = 0
    while True:
        await ReadOnly()
        if dut.hash_done_o.value == 1:
            break
        await RisingEdge(dut.clk_i)
    cyc = int((cocotb.utils.get_sim_time("ns") - t0) / 10)
    await RisingEdge(dut.clk_i)          # digest_q cập nhật ở cạnh clock ngay sau hash_done
    await ReadOnly()
    d = int(dut.digest_o.value)
    hw = [(d >> (64 * k)) & 0xFFFFFFFF for k in range(8)]   # digest_o[k], nửa dưới
    dut._log.info("digest_o words: %s", " ".join(f"{x:08x}" for x in hw))
    await RisingEdge(dut.clk_i)
    return b"".join(x.to_bytes(4, "big") for x in hw), cyc

@cocotb.test()
async def measure(dut):
    cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
    for s in ("wipe_secret_i","wipe_v_i","fifo_rvalid_i","fifo_rdata_i","hash_start_i","hash_stop_i",
              "hash_continue_i","hash_process_i","message_length_i","digest_i","digest_we_i"):
        getattr(dut, s).value = 0
    dut.sha_en_i.value = 1
    dut.digest_mode_i.value = 1          # SHA2_256
    dut.rst_ni.value = 0
    await ClockCycles(dut.clk_i, 3)
    dut.rst_ni.value = 1
    await ClockCycles(dut.clk_i, 2)
    for m in (b"", bytes(range(64))):
        dig, cyc = await run_msg(dut, m)
        dut._log.info("DBG len=%d hw=%s sw=%s", len(m), dig.hex(), hashlib.sha256(m).hexdigest())
    res = {}
    for nblk in (4, 20):                  # message dài đúng nblk block (+1 block padding)
        m = os.urandom(64 * nblk)
        dig, cyc = await run_msg(dut, m)
        dut._log.info("hashlib       : %s", hashlib.sha256(m).hexdigest())
        assert dig == hashlib.sha256(m).digest(), "điều khiển engine sai"
        res[nblk] = cyc
        dut._log.info("%d block dữ liệu: %d cycle", nblk, cyc)
    per = (res[20] - res[4]) / 16
    dut._log.info("OpenTitan prim_sha2 (SHA-256, dữ liệu liên tục): %.1f cycle/block", per)
