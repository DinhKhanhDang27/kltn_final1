"""Test tích hợp DMA → sha256_cluster (TEST-DI1): DMA đọc message từ RAM, cụm băm, so digest với hashlib.

Message nhiều độ dài (1, 55, 56, 63, 64, 65, 119, 1000, 4096, 5000 byte, kể cả cắt ngang biên 4 KB). Chế độ FILE.
Kết quả lấy qua APB của cluster (RES_META pop, RES_DIGEST0..7). Đây là chứng minh thứ tự byte, tkeep, tlast và tuser
của DMA khớp hợp đồng của cluster.
"""
import hashlib
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles
from cocotbext.axi import AxiBus, AxiMaster, AxiRamRead, AxiReadBus
from cocotbext.axi.constants import AxiResp

from apb_master import ApbMaster  # hw/dv/common (simflow đặt vào PYTHONPATH)

SRC, LEN, TLO, THI, CTRL, STATUS = 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14
C_CTRL, RES_META, RES_FRAME_ID, RES_LEN, RES_CHUNK, RES_DIGEST0 = 0x08, 0x100, 0x104, 0x108, 0x10C, 0x120
MODE_FILE = 0


def make_tuser(frame_id, stream_id, mode=MODE_FILE, hmac=0, keyslot=0):
    # msg_user_t: {frame_id[31:0], stream_id[15:0], mode[1:0], hmac, keyslot[1:0]}
    return (frame_id << 21) | (stream_id << 5) | (mode << 3) | (hmac << 2) | keyslot


@cocotb.test(timeout_time=4000, timeout_unit="us")
async def test_di1_dma_to_cluster_digest(dut):
    """DI1: mọi message qua DMA cho digest SHA-256 đúng như hashlib; frame_id, stream_id, len đúng."""
    random.seed(int(os.environ.get("SEED", "23")))
    cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
    axi = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False)
    ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False,
                     size=1 << 16)
    apb = ApbMaster(dut)
    apb.idle()
    dut.inject_rerr.value = 0
    dut.rst_ni.value = 0
    await ClockCycles(dut.clk_i, 4)
    dut.rst_ni.value = 1
    await ClockCycles(dut.clk_i, 3)
    await apb.write(C_CTRL, 1)                       # cluster: en = 1, nguồn AXIS

    async def wr(off, v):
        w = await axi.write(off, v.to_bytes(4, "little"), awid=1)
        assert w.resp == AxiResp.OKAY

    for k, n in enumerate((1, 55, 56, 63, 64, 65, 119, 1000, 4096, 5000)):
        msg = bytes(random.getrandbits(8) for _ in range(n))
        src = [0x100, 0x1F10, 0x2000, 0xFF0][k % 4]
        ram.write(src, msg)
        tuser = make_tuser(frame_id=0x1000 + k, stream_id=7 + k)
        await wr(SRC, src)
        await wr(LEN, n)
        await wr(TLO, tuser & 0xFFFFFFFF)
        await wr(THI, tuser >> 32)
        await wr(CTRL, 1)
        for _ in range(60000):                       # chờ cluster có kết quả
            meta = await apb.read(RES_META)
            if (meta >> 31) & 1:
                break
        else:
            raise AssertionError(f"cluster không trả kết quả cho message {n} byte")
        assert not (meta >> 19) & 1, f"cluster báo lỗi ở message {n} byte: meta={meta:#x}"
        assert meta & 0xFFFF == 7 + k
        assert await apb.read(RES_FRAME_ID) == 0x1000 + k
        assert await apb.read(RES_LEN) == n
        await apb.read(RES_CHUNK)
        dg = b""
        for i in range(8):
            dg += (await apb.read(RES_DIGEST0 + 4 * i)).to_bytes(4, "big")
        assert dg == hashlib.sha256(msg).digest(), f"digest sai ở message {n} byte"
