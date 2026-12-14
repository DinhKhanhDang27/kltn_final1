"""Testbench cocotb cho sha256_cluster (BLK-SHA256CL-001, D41, D42) — bộ TEST-CL1…CL9.

Mô hình tham chiếu viết độc lập với RTL, đối chiếu với hashlib/hmac và vector chính thức:
  - FILE : SHA-256 chuẩn (NIST CAVP SHA256ShortMsg/LongMsg)
  - VIDEO: leaf i = SHA256("SVPL" || i (32 bit BE) || đoạn_i), đoạn 4096 byte, message rỗng = một đoạn rỗng,
           độ dài chia hết 4096 không sinh đoạn rỗng thừa (REQ-FUNC-002); root = SHA256("SVPN" || frame_id || n || leaves)
  - HMAC : RFC 4231 (đọc thẳng từ docs/references/standards/rfc4231.txt) và NIST CAVP HMAC.rsp [L=32];
           key > 64 byte do "firmware" băm trước (K' = SHA256(K)) rồi nạp vào keyring
Kết quả lấy qua APB: đọc RES_META (pop) rồi RES_FRAME_ID/LEN/CHUNK/DIGEST0..7 (D40).
Tham số cấu hình (NumCores, InFifoDepth, ...) lấy từ biến môi trường PARAM_* do simflow xuất.
"""
import csv
import datetime as dt
import hashlib
import hmac
import os
import random
import re
import subprocess
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Lock, ReadOnly, RisingEdge

from nist_vectors import VEC_DIR, parse_rsp

NUM_CORES = int(os.environ.get("PARAM_NumCores", "4"))
RES_DEPTH = int(os.environ.get("PARAM_ResFifoDepth", "16"))
IN_DEPTH = int(os.environ.get("PARAM_InFifoDepth", "1024"))
CPU_DEPTH = int(os.environ.get("PARAM_CpuFifoDepth", "16"))
NCHUNKS = int(os.environ.get("CL_NCHUNKS", "64"))  # độ dài frame của test_throughput_video (D42)
REPO = Path(__file__).resolve().parents[4]

# Offset thanh ghi (data/sha256_cluster_regs.yml)
ID, CFG, CTRL, STATUS, IRQ_EN, IRQ_STATUS, ERR_FLAGS = 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18
PERF_CYCLES, PERF_BLOCKS = 0x20, 0x24
CPU_MSG_CTRL, CPU_MSG_ID, CPU_DATA, CPU_FIFO_LVL = 0x40, 0x44, 0x48, 0x4C
KEY_SEL, KEY_LEN, KEY_DATA, KEY_CMD, KEY_STATUS = 0x80, 0x84, 0x88, 0x8C, 0x90
RES_META, RES_FRAME_ID, RES_LEN, RES_CHUNK, RES_DIGEST0 = 0x100, 0x104, 0x108, 0x10C, 0x120
ERR_PROTO, ERR_KEYSLOT, ERR_CPU_FULL, ERR_MODE = 1, 2, 4, 8

FILE, VIDEO720, VIDEO1080 = 0, 1, 2
CHUNK = 4096


# ----------------------------------------------------------------------------- mô hình tham chiếu
def model_results(msg: bytes, mode: int, hmac_key: bytes | None = None):
    """Danh sách (chunk_idx, last_chunk, len_bytes, digest) mà cluster phải trả cho một message."""
    if hmac_key is not None:
        assert mode == FILE
        return [(0, 1, len(msg), hmac.new(hmac_key, msg, hashlib.sha256).digest())]
    if mode == FILE:
        return [(0, 1, len(msg), hashlib.sha256(msg).digest())]
    chunks = [msg[i:i + CHUNK] for i in range(0, len(msg), CHUNK)] or [b""]
    return [(i, int(i == len(chunks) - 1), len(c),
             hashlib.sha256(b"SVPL" + i.to_bytes(4, "big") + c).digest()) for i, c in enumerate(chunks)]


def model_root(frame_id: int, leaves: list[bytes]) -> bytes:
    """Gốc Merkle tầng 2 (D32): SHA256("SVPN" || frame_id || n_chunks || leaf_0 || ...)."""
    return hashlib.sha256(b"SVPN" + frame_id.to_bytes(4, "big") + len(leaves).to_bytes(4, "big")
                          + b"".join(leaves)).digest()


def model_blocks(msg: bytes, mode: int, hmac_on: bool = False) -> int:
    """Số block đã nén của một message (REQ-FUNC-010): ⌊(L+8)/64⌋+1 mỗi job, VIDEO tính cả header 8 byte,
    HMAC thêm 1 block cho bước ngoài (block ipad/opad đã tính ở job khóa)."""
    if mode == FILE:
        return (len(msg) + 8) // 64 + 1 + (1 if hmac_on else 0)
    chunks = [msg[i:i + CHUNK] for i in range(0, len(msg), CHUNK)] or [b""]
    return sum((len(c) + 8 + 8) // 64 + 1 for c in chunks)


def rfc4231_vectors():
    """Đọc (số, key, data, tag256) từ RFC 4231; test case 5 là tag cắt còn 128 bit."""
    text = (REPO / "docs/references/standards/rfc4231.txt").read_text()
    out = []
    pat = r"^4\.\d+\.\s+Test Case (\d+)\s*$(.*?)(?=^4\.\d+\.\s+Test Case|^5\.\s)"
    for m in re.finditer(pat, text, re.S | re.M):
        n, body = int(m.group(1)), m.group(2)
        fields, cur = {}, None
        for line in body.splitlines():
            fm = re.match(r"^\s+(Key|Data|HMAC-SHA-256)\s*=?\s+([0-9a-f]+)(\s+\(.*\))?\s*$", line)
            if fm:
                cur = fm.group(1)
                fields[cur] = fields.get(cur, "") + fm.group(2)
                continue
            if re.match(r"^\s+(HMAC-SHA-\d+|Key|Data)\b", line):
                cur = None
                continue
            cm = re.match(r"^\s+([0-9a-f]+)(\s+\(.*\))?\s*$", line)
            if cm and cur:
                fields[cur] += cm.group(1)
            else:
                cur = None
        out.append((n, bytes.fromhex(fields["Key"]), bytes.fromhex(fields["Data"]),
                    bytes.fromhex(fields["HMAC-SHA-256"])))
    return out


def apb_pack(psel, penable, pwrite, addr, data):
    """apb_req_t: psel, penable, pwrite, paddr[31:0], pwdata[31:0], pstrb[3:0], pprot[2:0]."""
    return (psel << 73) | (penable << 72) | (pwrite << 71) | (addr << 39) | (data << 7) | (0xF << 3)


class ClusterTb:
    def __init__(self, dut, gap_prob=0.0):
        self.dut = dut
        self.gap_prob = gap_prob
        self.expected = []          # kết quả mong đợi theo thứ tự chấp nhận message (dict từng phần)
        self.apb_lock = Lock()      # nhiều coroutine dùng chung bus APB (gửi CPU + đọc kết quả)
        cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())

    async def reset(self):
        d = self.dut
        d.msg_tvalid_i.value = 0
        d.msg_tdata_i.value = 0
        d.msg_tkeep_i.value = 0
        d.msg_tlast_i.value = 0
        d.msg_tuser_i.value = 0
        d.apb_req_i.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)

    # ---------------------------------------------------------------- APB
    async def apb_write(self, addr, data):
        d = self.dut
        async with self.apb_lock:
            d.apb_req_i.value = apb_pack(1, 0, 1, addr, data)
            await RisingEdge(d.clk_i)
            d.apb_req_i.value = apb_pack(1, 1, 1, addr, data)
            await RisingEdge(d.clk_i)
            d.apb_req_i.value = 0
            await RisingEdge(d.clk_i)

    async def apb_read(self, addr):
        d = self.dut
        async with self.apb_lock:
            d.apb_req_i.value = apb_pack(1, 0, 0, addr, 0)
            await RisingEdge(d.clk_i)
            d.apb_req_i.value = apb_pack(1, 1, 0, addr, 0)
            await ReadOnly()
            rsp = int(d.apb_rsp_o.value)
            await RisingEdge(d.clk_i)
            d.apb_req_i.value = 0
            await RisingEdge(d.clk_i)
        assert rsp & 1 == 0, f"PSLVERR khi đọc {addr:#x}"
        return (rsp >> 1) & 0xFFFFFFFF

    async def enable(self, src_sel=0, en=1):
        await self.apb_write(CTRL, en | (src_sel << 1))

    async def soft_reset(self, src_sel=0):
        await self.apb_write(CTRL, 1 | (src_sel << 1) | 4)

    # ---------------------------------------------------------------- nguồn AXIS
    async def send_axis(self, msg: bytes, frame_id=0, stream_id=0, mode=FILE, hmac_on=0, keyslot=0,
                        bad_keep=None):
        """bad_keep: None | 'first' | 'mid' | 'last' — cố ý vi phạm quy ước tkeep ở beat tương ứng."""
        d = self.dut
        user = (frame_id << 21) | (stream_id << 5) | (mode << 3) | (hmac_on << 2) | keyslot
        beats = [msg[i:i + 4] for i in range(0, len(msg), 4)] or [b""]
        bad_idx = {None: -1, "first": 0, "mid": len(beats) // 2, "last": len(beats) - 1}[bad_keep]
        for i, b in enumerate(beats):
            while self.gap_prob and random.random() < self.gap_prob:
                d.msg_tvalid_i.value = 0
                await RisingEdge(d.clk_i)
            last = i == len(beats) - 1
            d.msg_tvalid_i.value = 1
            d.msg_tdata_i.value = int.from_bytes(b.ljust(4, b"\x00"), "big")
            keep = (0xF0 >> len(b)) & 0xF
            if i == bad_idx:
                keep = 0b0101 if last else 0b0111
            d.msg_tkeep_i.value = keep
            d.msg_tlast_i.value = int(last)
            d.msg_tuser_i.value = user
            for _ in range(400000):
                await ReadOnly()
                rdy = d.msg_tready_o.value == 1
                await RisingEdge(d.clk_i)
                if rdy:
                    break
            else:
                raise TimeoutError("msg_tready_o không lên (deadlock?)")
        d.msg_tvalid_i.value = 0
        d.msg_tlast_i.value = 0

    # ---------------------------------------------------------------- nguồn CPU
    async def send_cpu(self, msg: bytes, frame_id=0, stream_id=0, mode=FILE, hmac_on=0, keyslot=0):
        await self.apb_write(CPU_MSG_ID, frame_id)
        words = [msg[i:i + 4] for i in range(0, len(msg), 4)]
        if not words:                        # message rỗng: sof, last, last_keep = 0 và một lần ghi bất kỳ
            ctrl = 1 | 2 | (hmac_on << 2) | (keyslot << 4) | (mode << 6) | (stream_id << 16)
            await self.apb_write(CPU_MSG_CTRL, ctrl)
            await self.apb_write(CPU_DATA, 0)
            return
        for i, w in enumerate(words):
            last = i == len(words) - 1
            ctrl = (int(i == 0)) | (int(last) << 1) | (hmac_on << 2) | (keyslot << 4) | (mode << 6) \
                | ((len(w) if last else 4) << 8) | (stream_id << 16)
            await self.apb_write(CPU_MSG_CTRL, ctrl)
            while (await self.apb_read(CPU_FIFO_LVL)) == 0:
                pass
            await self.apb_write(CPU_DATA, int.from_bytes(w.ljust(4, b"\x00"), "big"))

    # ---------------------------------------------------------------- keyring
    async def write_key(self, slot, key: bytes, garbage=True):
        """Ghi key vào bộ đệm; byte sau độ dài key (và các word còn lại) là rác ngẫu nhiên nếu garbage."""
        assert len(key) <= 64
        await self.apb_write(KEY_SEL, slot)
        await self.apb_write(KEY_LEN, len(key))
        padded = key + (os.urandom(64 - len(key)) if garbage else b"")
        nwords = 16 if garbage else (len(key) + 3) // 4
        for i in range(nwords):
            await self.apb_write(KEY_DATA, int.from_bytes(padded[4 * i:4 * i + 4].ljust(4, b"\x00"), "big"))

    async def load_key(self, slot, key: bytes, garbage=True):
        await self.write_key(slot, key, garbage)
        await self.apb_write(KEY_CMD, 1)
        await self.wait_key_idle()
        st = await self.apb_read(KEY_STATUS)
        assert (st >> slot) & 1, f"keyslot {slot} chưa hợp lệ sau load (KEY_STATUS={st:#x})"

    async def clear_key(self, slot):
        await self.apb_write(KEY_SEL, slot)
        await self.apb_write(KEY_CMD, 2)
        await self.wait_key_idle()

    async def wait_key_idle(self, limit=3000):
        for _ in range(limit):
            if not (await self.apb_read(KEY_STATUS)) & 0x100:
                return
        raise TimeoutError("keyring bận quá lâu")

    # ---------------------------------------------------------------- kết quả
    async def pop_result(self):
        meta = await self.apb_read(RES_META)
        if not (meta >> 31) & 1:
            return None
        r = {"stream_id": meta & 0xFFFF, "mode": (meta >> 16) & 3, "hmac": (meta >> 18) & 1,
             "err": (meta >> 19) & 1}
        r["frame_id"] = await self.apb_read(RES_FRAME_ID)
        r["len"] = await self.apb_read(RES_LEN)
        chunk = await self.apb_read(RES_CHUNK)
        r["chunk_idx"], r["last_chunk"] = chunk & 0xFFFF, (chunk >> 16) & 1
        dg = b""
        for k in range(8):
            dg += (await self.apb_read(RES_DIGEST0 + 4 * k)).to_bytes(4, "big")
        r["digest"] = dg
        return r

    async def collect(self, n, read_delay=0, idle_limit=1500):
        """Đọc n kết quả; read_delay = số cycle nghỉ ngẫu nhiên tối đa giữa hai lần đọc (FIFO kết quả đầy lên)."""
        out, idle = [], 0
        while len(out) < n:
            if read_delay:
                await ClockCycles(self.dut.clk_i, random.randint(0, read_delay))
            r = await self.pop_result()
            if r is None:
                idle += 1
                assert idle < idle_limit, f"chỉ nhận {len(out)}/{n} kết quả (treo?)"
                await ClockCycles(self.dut.clk_i, 20)
            else:
                idle = 0
                out.append(r)
        return out

    def expect(self, msg, frame_id, stream_id, mode, hmac_key=None):
        for ci, lc, ln, dg in model_results(msg, mode, hmac_key):
            self.expected.append({"stream_id": stream_id, "mode": mode, "hmac": int(hmac_key is not None),
                                  "err": 0, "frame_id": frame_id, "len": ln, "chunk_idx": ci,
                                  "last_chunk": lc, "digest": dg})

    def expect_err(self, frame_id, stream_id, mode, hmac_on, **extra):
        e = {"stream_id": stream_id, "mode": mode, "hmac": int(hmac_on), "err": 1, "frame_id": frame_id,
             "digest": bytes(32)}
        e.update(extra)
        self.expected.append(e)

    def check(self, got):
        assert len(got) == len(self.expected), f"{len(got)} kết quả, mong đợi {len(self.expected)}"
        for i, (g, e) in enumerate(zip(got, self.expected)):
            for k in e:
                assert g[k] == e[k], (f"kết quả #{i} trường {k}: nhận {g[k]!r}, mong đợi {e[k]!r}"
                                      if k != "digest" else
                                      f"kết quả #{i} digest sai: {g[k].hex()} != {e[k].hex()} ({e})")
        self.expected = []

    async def err_flags(self):
        return await self.apb_read(ERR_FLAGS)


async def start(dut, src_sel=0, gap_prob=0.0):
    tb = ClusterTb(dut, gap_prob)
    await tb.reset()
    await tb.enable(src_sel)
    return tb


def rand_bytes(rng, n):
    return bytes(rng.randrange(256) for _ in range(n))


async def send_list(tb, items):
    """items: (msg, frame_id, stream_id, mode, keyslot|None)"""
    for msg, fid, sid, mode, slot in items:
        await tb.send_axis(msg, frame_id=fid, stream_id=sid, mode=mode, hmac_on=int(slot is not None),
                           keyslot=slot or 0)


# ============================================================================= TEST-CL6: thanh ghi
@cocotb.test()
async def test_reset_and_cfg(dut):
    tb = ClusterTb(dut)
    await tb.reset()
    assert await tb.apb_read(ID) == 0x53484132
    cfg = await tb.apb_read(CFG)
    assert cfg & 0xFF == NUM_CORES
    assert (cfg >> 8) & 0xFF == RES_DEPTH.bit_length() - 1
    assert (cfg >> 16) & 3 == 3
    assert (cfg >> 24) & 0xF == IN_DEPTH.bit_length() - 1
    assert await tb.apb_read(CTRL) == 0                      # REQ-RST-001
    assert await tb.apb_read(KEY_STATUS) == 0
    assert (await tb.apb_read(RES_META)) >> 31 == 0
    assert await tb.apb_read(ERR_FLAGS) == 0
    assert await tb.apb_read(IRQ_STATUS) == 0
    assert await tb.apb_read(STATUS) & 0xFF == 0
    assert (await tb.apb_read(STATUS)) >> 16 & 7 == 0b001   # res_empty = 1, res_full = 0, key_busy = 0
    assert await tb.apb_read(PERF_BLOCKS) == 0 and await tb.apb_read(PERF_CYCLES) == 0
    assert await tb.apb_read(CPU_FIFO_LVL) == min(CPU_DEPTH, 255)
    assert dut.irq_o.value == 0


@cocotb.test()
async def test_en_gating_and_src_sel(dut):
    """REQ-IF-001: CTRL.en = 0 hoặc src_sel = 1 thì msg_tready_o = 0 và không nhận message."""
    tb = ClusterTb(dut)
    await tb.reset()
    dut.msg_tvalid_i.value = 1
    dut.msg_tdata_i.value = 0x61626300
    dut.msg_tkeep_i.value = 0b1110
    dut.msg_tlast_i.value = 1
    dut.msg_tuser_i.value = 0
    for _ in range(40):                          # en = 0
        await ReadOnly()
        assert dut.msg_tready_o.value == 0
        await RisingEdge(dut.clk_i)
    await tb.enable(src_sel=1)                   # en = 1 nhưng nguồn là CPU
    for _ in range(40):
        await ReadOnly()
        assert dut.msg_tready_o.value == 0
        await RisingEdge(dut.clk_i)
    await tb.enable(src_sel=0)                   # beat đang chờ được nhận
    got = None
    for _ in range(100):
        await ReadOnly()
        if dut.msg_tready_o.value == 1:
            got = True
        await RisingEdge(dut.clk_i)
        if got:
            break
    assert got, "msg_tready_o không lên sau khi bật en"
    dut.msg_tvalid_i.value = 0
    (r,) = await tb.collect(1)
    assert r["digest"] == hashlib.sha256(b"abc").digest() and r["len"] == 3


@cocotb.test()
async def test_result_pop_semantics(dut):
    """REQ-FUNC-007: đọc RES_META là pop; hai lần đọc liên tiếp ra hai phần tử khác nhau; FIFO rỗng thì
    valid = 0 và RES_* giữ nguyên."""
    tb = await start(dut)
    msgs = [b"first", b"second message", b"third"]
    await send_list(tb, [(m, 100 + i, 40 + i, FILE, None) for i, m in enumerate(msgs)])
    await ClockCycles(dut.clk_i, 600)           # cả ba kết quả đã nằm trong FIFO
    got = []
    for i in range(3):                           # đọc liên tiếp, không đọc RES_* ở giữa
        meta = await tb.apb_read(RES_META)
        assert meta >> 31 == 1
        got.append((meta & 0xFFFF, await tb.apb_read(RES_FRAME_ID), await tb.apb_read(RES_LEN)))
    assert got == [(40, 100, 5), (41, 101, 14), (42, 102, 5)], got
    snap = [await tb.apb_read(a) for a in (RES_FRAME_ID, RES_LEN, RES_CHUNK, RES_DIGEST0)]
    for _ in range(3):                           # rỗng: valid = 0, snapshot không đổi
        assert (await tb.apb_read(RES_META)) >> 31 == 0
        assert [await tb.apb_read(a) for a in (RES_FRAME_ID, RES_LEN, RES_CHUNK, RES_DIGEST0)] == snap
    # hai lần đọc RES_META sát nhau (không có đọc khác xen giữa) ra hai phần tử khác nhau
    await send_list(tb, [(m, 200 + i, 50 + i, FILE, None) for i, m in enumerate(msgs[:2])])
    await ClockCycles(dut.clk_i, 400)
    m1 = await tb.apb_read(RES_META)
    m2 = await tb.apb_read(RES_META)
    assert (m1 & 0xFFFF, m2 & 0xFFFF) == (50, 51) and m1 >> 31 and m2 >> 31, (hex(m1), hex(m2))
    assert await tb.apb_read(RES_FRAME_ID) == 201


@cocotb.test()
async def test_irq_and_status(dut):
    """REQ-FUNC-008: irq_o = |(IRQ_STATUS & IRQ_EN), w1c; cờ lỗi dính w1c; STATUS busy/res_empty."""
    tb = await start(dut)
    await tb.apb_write(IRQ_EN, 0)
    tb.expect(b"irq", 1, 1, FILE)
    await tb.send_axis(b"irq", frame_id=1, stream_id=1)
    await ClockCycles(dut.clk_i, 400)
    assert await tb.apb_read(IRQ_STATUS) == 1 and dut.irq_o.value == 0       # đã đặt, chưa cho phép
    assert (await tb.apb_read(STATUS)) >> 16 & 1 == 0                        # res_empty = 0
    await tb.apb_write(IRQ_EN, 1)
    await ClockCycles(dut.clk_i, 3)
    assert dut.irq_o.value == 1
    await tb.apb_write(IRQ_STATUS, 1)                                        # w1c
    await ClockCycles(dut.clk_i, 3)
    assert await tb.apb_read(IRQ_STATUS) == 0 and dut.irq_o.value == 0
    tb.check(await tb.collect(1))
    assert (await tb.apb_read(STATUS)) >> 16 & 1 == 1                        # res_empty = 1
    # lỗi: hmac với slot chưa nạp → ERR_FLAGS.keyslot, IRQ_STATUS.err
    await tb.apb_write(IRQ_EN, 2)
    await tb.send_axis(b"x", frame_id=2, stream_id=2, hmac_on=1, keyslot=1)
    await ClockCycles(dut.clk_i, 400)
    assert await tb.err_flags() == ERR_KEYSLOT
    assert (await tb.apb_read(IRQ_STATUS)) & 2 and dut.irq_o.value == 1
    await tb.apb_write(ERR_FLAGS, ERR_KEYSLOT)                               # w1c
    await tb.apb_write(IRQ_STATUS, 3)
    await ClockCycles(dut.clk_i, 3)
    assert await tb.err_flags() == 0 and dut.irq_o.value == 0
    (e,) = await tb.collect(1)
    assert e["err"] == 1 and e["digest"] == bytes(32) and e["frame_id"] == 2 and e["hmac"] == 1
    # busy: đang xử lý message dài thì STATUS.busy khác 0, xong thì về 0
    big = bytes(8000)
    tb.expect(big, 3, 3, FILE)
    s = cocotb.start_soon(tb.send_axis(big, frame_id=3, stream_id=3))
    await ClockCycles(dut.clk_i, 300)
    assert (await tb.apb_read(STATUS)) & 0xFF != 0
    await s
    tb.check(await tb.collect(1))
    await ClockCycles(dut.clk_i, 50)
    assert (await tb.apb_read(STATUS)) & 0xFF == 0


# ============================================================================= TEST-CL1: FILE
@cocotb.test()
async def test_file_lengths_axis(dut):
    """Mọi độ dài 0..200 byte và các độ dài quanh biên block, qua AXIS."""
    tb = await start(dut)
    rng = random.Random(1)
    lens = list(range(0, 201)) + [255, 256, 257, 1000, 4095, 4096, 4097]
    msgs = [rand_bytes(rng, n) for n in lens]
    for fid, m in enumerate(msgs):
        tb.expect(m, fid, 7, FILE)
    sender = cocotb.start_soon(send_list(tb, [(m, fid, 7, FILE, None) for fid, m in enumerate(msgs)]))
    got = await tb.collect(len(msgs))
    await sender
    tb.check(got)


@cocotb.test()
async def test_file_nist_vectors(dut):
    """NIST CAVP SHA256ShortMsg (65 vector) và 16 vector đầu của SHA256LongMsg, qua AXIS."""
    tb = await start(dut)
    recs = parse_rsp(VEC_DIR / "SHA256ShortMsg.rsp") + parse_rsp(VEC_DIR / "SHA256LongMsg.rsp")[:16]
    items = []
    for i, r in enumerate(recs):
        n = int(r["Len"]) // 8
        msg = bytes.fromhex(r["Msg"])[:n]
        items.append((msg, i, 9, FILE, None))
        tb.expected.append({"stream_id": 9, "mode": FILE, "hmac": 0, "err": 0, "frame_id": i, "len": n,
                            "chunk_idx": 0, "last_chunk": 1, "digest": bytes.fromhex(r["MD"])})
    sender = cocotb.start_soon(send_list(tb, items))
    got = await tb.collect(len(items))
    await sender
    tb.check(got)
    dut._log.info("NIST CAVP SHA-256: %d vector PASS", len(items))


@cocotb.test()
async def test_file_large(dut):
    """Message FILE lớn hơn FIFO vào (D41: không treo)."""
    tb = await start(dut)
    rng = random.Random(2)
    msg = rand_bytes(rng, 3 * IN_DEPTH * 4 + 13)
    tb.expect(msg, 5, 1, FILE)
    sender = cocotb.start_soon(tb.send_axis(msg, frame_id=5, stream_id=1, mode=FILE))
    got = await tb.collect(1)
    await sender
    tb.check(got)


# ============================================================================= TEST-CL2: VIDEO
@cocotb.test()
async def test_video_chunking(dut):
    """Frame nhiều đoạn, đoạn cuối ngắn, chia hết 4096, rỗng; số đoạn không chia hết cho NumCores;
    chế độ 1080 giống 720."""
    tb = await start(dut)
    rng = random.Random(3)
    sizes = [CHUNK * 3 + 100, CHUNK * 2, 1000, 0, CHUNK, CHUNK + 1, 7, CHUNK * 5 - 1, CHUNK * 7 + 4, 4]
    items = []
    for fid, n in enumerate(sizes):
        m = rand_bytes(rng, n)
        mode = VIDEO1080 if fid % 3 == 2 else VIDEO720
        tb.expect(m, fid, 3, mode)
        items.append((m, fid, 3, mode, None))
    s = cocotb.start_soon(send_list(tb, items))
    got = await tb.collect(len(tb.expected))
    await s
    tb.check(got)


@cocotb.test()
async def test_merkle_tier2_via_cpu(dut):
    """Tầng 2 Merkle (D32): firmware lấy leaf từ kết quả VIDEO rồi băm "SVPN"||frame_id||n||leaves qua
    đường CPU (đổi src_sel ở ranh giới message)."""
    tb = await start(dut)
    rng = random.Random(6)
    frame = rand_bytes(rng, CHUNK * 4 + 321)
    tb.expect(frame, 77, 5, VIDEO720)
    s = cocotb.start_soon(tb.send_axis(frame, frame_id=77, stream_id=5, mode=VIDEO720))
    leaves = await tb.collect(5)
    await s
    tb.check(list(leaves))
    node = b"SVPN" + (77).to_bytes(4, "big") + (5).to_bytes(4, "big") + b"".join(r["digest"] for r in leaves)
    await tb.enable(src_sel=1)
    await tb.send_cpu(node, frame_id=77, stream_id=5, mode=FILE)
    (root,) = await tb.collect(1)
    assert root["digest"] == model_root(77, [r["digest"] for r in leaves])
    assert root["len"] == len(node)


# ============================================================================= TEST-CL3: HMAC
@cocotb.test()
async def test_hmac_rfc4231(dut):
    """RFC 4231 test case 1…7 (đọc từ rfc4231.txt); key > 64 byte do firmware băm trước."""
    tb = await start(dut)
    vecs = rfc4231_vectors()
    assert [v[0] for v in vecs] == [1, 2, 3, 4, 5, 6, 7], [v[0] for v in vecs]
    for n, key, data, tag in vecs:
        k = hashlib.sha256(key).digest() if len(key) > 64 else key
        await tb.load_key(n % 4, k)
        await tb.send_axis(data, frame_id=n, stream_id=1, mode=FILE, hmac_on=1, keyslot=n % 4)
        (r,) = await tb.collect(1)
        assert r["err"] == 0 and r["hmac"] == 1 and r["frame_id"] == n and r["len"] == len(data)
        assert r["digest"][: len(tag)] == tag, f"RFC 4231 case {n}: {r['digest'].hex()} != {tag.hex()}"
    dut._log.info("HMAC RFC 4231: %d test case PASS", len(vecs))


@cocotb.test()
async def test_hmac_cavp(dut):
    """NIST CAVP HMAC.rsp [L=32] (225 vector; key 40..74 byte, key > 64 byte băm trước), tag cắt theo Tlen."""
    tb = await start(dut)
    recs = parse_rsp(VEC_DIR / "HMAC.rsp", section="[L=32]")
    n = 0
    for i, r in enumerate(recs):
        key, msg = bytes.fromhex(r["Key"]), bytes.fromhex(r["Msg"])
        k = hashlib.sha256(key).digest() if len(key) > 64 else key
        slot = i % 4
        await tb.load_key(slot, k, garbage=(i % 2 == 0))
        await tb.send_axis(msg, frame_id=i, stream_id=2, mode=FILE, hmac_on=1, keyslot=slot)
        (res,) = await tb.collect(1)
        assert res["digest"][: int(r["Tlen"])].hex() == r["Mac"], f"CAVP HMAC COUNT={r['Count']}"
        n += 1
    dut._log.info("HMAC CAVP [L=32]: %d vector PASS", n)


@cocotb.test()
async def test_hmac_pipeline_and_slots(dut):
    """Nhiều message HMAC xen kẽ nhiều slot, FILE thường và message khác độ dài trong cùng luồng."""
    tb = await start(dut)
    rng = random.Random(8)
    keys = [rand_bytes(rng, n) for n in (1, 20, 63, 64)]
    for s, k in enumerate(keys):
        await tb.load_key(s, k)
    items = []
    for fid in range(24):
        n = rng.choice([0, 1, 55, 56, 64, 100, 700])
        m = rand_bytes(rng, n)
        slot = rng.choice([None, 0, 1, 2, 3])
        tb.expect(m, fid, 4, FILE, hmac_key=None if slot is None else keys[slot])
        items.append((m, fid, 4, FILE, slot))
    s = cocotb.start_soon(send_list(tb, items))
    got = await tb.collect(len(items))
    await s
    tb.check(got)


@cocotb.test()
async def test_key_reload_between_messages(dut):
    """D46: lệnh nạp key thực hiện ngay ở ranh giới message, không chờ HMAC đang chạy. Mọi message nhận
    trước lệnh phải ra HMAC của key cũ dù còn nằm trong FIFO/hàng đợi của nhiều lane; message nhận lúc key
    đang tính báo lỗi keyslot; message nhận sau khi xong ra HMAC của key mới. Thứ tự kết quả: A* E* B*."""
    tb = await start(dut)
    key_a, key_b = b"key A " * 5, bytes(range(40))
    await tb.load_key(0, key_a)
    rng = random.Random(9)
    n_before = 6                                 # message đã nhận hết trước lệnh, còn nằm trong lane
    lens = [200] * n_before + [rng.randrange(1, 60) for _ in range(30)]
    msgs = [rand_bytes(rng, n) for n in lens]

    async def send(i):
        await tb.send_axis(msgs[i], frame_id=i + 1, stream_id=1, mode=FILE, hmac_on=1, keyslot=0)

    async def sender():
        for i in range(n_before, len(msgs)):
            await send(i)

    # Thu kết quả chạy song song: FIFO kết quả và hàng đợi job nhỏ, gửi hết rồi mới đọc sẽ treo
    col = cocotb.start_soon(tb.collect(len(msgs)))
    for i in range(n_before):
        await send(i)                            # AXIS nhanh hơn engine: các message này còn đang băm
    await tb.write_key(0, key_b)
    s = cocotb.start_soon(sender())              # message sau lệnh: lỗi keyslot rồi key mới
    await tb.apb_write(KEY_CMD, 1)               # load lúc HMAC đang chạy
    await s
    got = await col
    await tb.wait_key_idle()
    assert (await tb.apb_read(KEY_STATUS)) & 1
    cls = []
    for i, (m, g) in enumerate(zip(msgs, got)):
        assert g["frame_id"] == i + 1, f"kết quả #{i} sai thứ tự (frame {g['frame_id']})"
        if g["err"]:
            assert g["digest"] == bytes(32)
            cls.append(1)
        elif g["digest"] == model_results(m, FILE, key_a)[0][3]:
            cls.append(0)
        elif g["digest"] == model_results(m, FILE, key_b)[0][3]:
            cls.append(2)
        else:
            raise AssertionError(f"kết quả #{i}: digest không khớp key cũ, key mới hay lỗi")
    assert cls == sorted(cls), f"thứ tự lớp kết quả sai (0 = key cũ, 1 = lỗi, 2 = key mới): {cls}"
    assert cls[:n_before] == [0] * n_before, f"message nhận trước lệnh phải dùng key cũ: {cls}"
    assert 1 in cls, f"message nhận lúc key đang tính phải báo lỗi keyslot: {cls}"
    assert (await tb.err_flags()) & ERR_KEYSLOT
    await tb.apb_write(ERR_FLAGS, ERR_KEYSLOT)
    m2 = rand_bytes(rng, 123)
    tb.expect(m2, 99, 1, FILE, hmac_key=key_b)
    await tb.send_axis(m2, frame_id=99, stream_id=1, mode=FILE, hmac_on=1, keyslot=0)
    tb.check(await tb.collect(1))


@cocotb.test()
async def test_key_buffer_and_clear(dut):
    """REQ-FUNC-006/INV-002: byte ≥ KEY_LEN bị che; bộ đệm xóa sau load (load lần hai không ghi key = key 0);
    KEY_DATA không đọc ngược được; clear vô hiệu slot; KEY_LEN > 64 báo lỗi và không bận."""
    tb = await start(dut)
    key = bytes(range(1, 22))                    # 21 byte: word cuối chứa 1 byte key + 3 byte rác
    await tb.load_key(1, key, garbage=True)
    assert await tb.apb_read(KEY_DATA) == 0
    assert await tb.apb_read(KEY_LEN) == 21
    msg = b"keyring check"
    tb.expect(msg, 1, 1, FILE, hmac_key=key)
    await tb.send_axis(msg, frame_id=1, stream_id=1, hmac_on=1, keyslot=1)
    tb.check(await tb.collect(1))
    # load lần hai không ghi dữ liệu mới: bộ đệm đã xóa nên key = 21 byte 0
    await tb.apb_write(KEY_SEL, 2)
    await tb.apb_write(KEY_LEN, 21)
    await tb.apb_write(KEY_CMD, 1)
    await tb.wait_key_idle()
    tb.expect(msg, 2, 1, FILE, hmac_key=bytes(21))
    await tb.send_axis(msg, frame_id=2, stream_id=1, hmac_on=1, keyslot=2)
    tb.check(await tb.collect(1))
    # KEY_LEN > 64: lỗi keyslot, không bận, slot cũ giữ nguyên
    await tb.apb_write(KEY_SEL, 1)
    await tb.apb_write(KEY_LEN, 65)
    await tb.apb_write(KEY_CMD, 1)
    await ClockCycles(dut.clk_i, 20)
    assert await tb.err_flags() == ERR_KEYSLOT
    st = await tb.apb_read(KEY_STATUS)
    assert st & 0x100 == 0 and st & 0xF == 0b0110, hex(st)
    await tb.apb_write(ERR_FLAGS, ERR_KEYSLOT)
    # clear: slot 1 mất hợp lệ, message HMAC dùng slot 1 báo lỗi
    await tb.clear_key(1)
    assert (await tb.apb_read(KEY_STATUS)) & 0xF == 0b0100
    await tb.send_axis(msg, frame_id=3, stream_id=1, hmac_on=1, keyslot=1)
    (e,) = await tb.collect(1)
    assert e["err"] == 1 and await tb.err_flags() == ERR_KEYSLOT


# ============================================================================= TEST-CL4: lỗi, đường CPU
@cocotb.test()
async def test_errors_axis(dut):
    """Mỗi message lỗi vẫn tạo đúng một kết quả err = 1, digest 0, đúng vị trí; luồng không treo."""
    tb = await start(dut)
    rng = random.Random(10)
    key = b"k" * 20
    await tb.load_key(0, key)
    good = [rand_bytes(rng, n) for n in (10, 100, 5000, 0, 33)]
    plan = [("ok", good[0], FILE), ("slot", b"abc", FILE), ("ok", good[1], FILE),
            ("mode", b"abcdef", VIDEO720), ("ok", good[2], VIDEO720),
            ("keep_first", rand_bytes(rng, 40), FILE), ("ok", good[3], FILE),
            ("keep_last", rand_bytes(rng, 41), FILE), ("keep_mid", rand_bytes(rng, 300), FILE),
            ("mode3", b"zz", 3), ("ok", good[4], FILE),
            ("slot_empty", b"", FILE), ("mode_long", rand_bytes(rng, 9000), VIDEO720)]
    want_flags = 0
    fid = 0
    sends = []
    for kind, msg, mode in plan:
        fid += 1
        if kind == "ok":
            tb.expect(msg, fid, 6, mode)
            sends.append(dict(msg=msg, frame_id=fid, stream_id=6, mode=mode))
        elif kind in ("slot", "slot_empty"):
            tb.expect_err(fid, 6, FILE, 1)
            want_flags |= ERR_KEYSLOT
            sends.append(dict(msg=msg, frame_id=fid, stream_id=6, mode=mode, hmac_on=1, keyslot=3))
        elif kind in ("mode", "mode_long"):
            tb.expect_err(fid, 6, mode, 1)
            want_flags |= ERR_MODE
            sends.append(dict(msg=msg, frame_id=fid, stream_id=6, mode=mode, hmac_on=1, keyslot=0))
        elif kind == "mode3":
            tb.expect_err(fid, 6, 3, 0)
            want_flags |= ERR_MODE
            sends.append(dict(msg=msg, frame_id=fid, stream_id=6, mode=3))
        else:
            tb.expect_err(fid, 6, FILE, 0)
            want_flags |= ERR_PROTO
            sends.append(dict(msg=msg, frame_id=fid, stream_id=6, mode=FILE, bad_keep=kind.split("_")[1]))

    async def sender():
        for kw in sends:
            await tb.send_axis(**kw)

    s = cocotb.start_soon(sender())
    got = await tb.collect(len(tb.expected))
    await s
    tb.check(got)
    assert await tb.err_flags() == want_flags, hex(await tb.err_flags())


@cocotb.test()
async def test_keep_error_in_video_chunk(dut):
    """tkeep sai ở đoạn thứ 2 của frame VIDEO: đoạn 0 đúng, đoạn 1 lỗi, phần còn lại bị nuốt, frame sau đúng."""
    tb = await start(dut)
    rng = random.Random(11)
    frame = rand_bytes(rng, CHUNK * 3 + 50)
    nxt = rand_bytes(rng, CHUNK + 10)
    r0 = model_results(frame, VIDEO720)[0]
    tb.expected.append({"stream_id": 2, "mode": VIDEO720, "hmac": 0, "err": 0, "frame_id": 1, "len": r0[2],
                        "chunk_idx": 0, "last_chunk": 0, "digest": r0[3]})
    tb.expect_err(1, 2, VIDEO720, 0, chunk_idx=1)
    tb.expect(nxt, 2, 2, VIDEO720)

    async def sender():
        d = tb.dut
        # gửi tay: beat thứ 1024 + 100 của frame có tkeep sai
        user = (1 << 21) | (2 << 5) | (VIDEO720 << 3)
        beats = [frame[i:i + 4] for i in range(0, len(frame), 4)]
        for i, b in enumerate(beats):
            d.msg_tvalid_i.value = 1
            d.msg_tdata_i.value = int.from_bytes(b.ljust(4, b"\x00"), "big")
            d.msg_tkeep_i.value = 0b0011 if i == 1124 else ((0xF0 >> len(b)) & 0xF)
            d.msg_tlast_i.value = int(i == len(beats) - 1)
            d.msg_tuser_i.value = user
            while True:
                await ReadOnly()
                rdy = d.msg_tready_o.value == 1
                await RisingEdge(d.clk_i)
                if rdy:
                    break
        d.msg_tvalid_i.value = 0
        await tb.send_axis(nxt, frame_id=2, stream_id=2, mode=VIDEO720)

    s = cocotb.start_soon(sender())
    got = await tb.collect(len(tb.expected))
    await s
    tb.check(got)
    assert await tb.err_flags() == ERR_PROTO


@cocotb.test()
async def test_cpu_path(dut):
    """Đường CPU cho kết quả giống AXIS: FILE/VIDEO/rỗng/HMAC; đổi nguồn ở ranh giới message."""
    tb = await start(dut, src_sel=1)
    rng = random.Random(4)
    key = rand_bytes(rng, 30)
    await tb.load_key(2, key)
    cases = [(0, FILE, None), (1, FILE, None), (37, FILE, None), (64, FILE, None), (5000, VIDEO720, None),
             (0, VIDEO720, None), (200, FILE, 2), (4096, VIDEO1080, None)]
    items = []
    for fid, (n, mode, slot) in enumerate(cases):
        m = rand_bytes(rng, n)
        tb.expect(m, fid, 11, mode, hmac_key=None if slot is None else key)
        items.append((m, fid, 11, mode, slot))

    async def sender():
        for m, fid, sid, mode, slot in items:
            await tb.send_cpu(m, frame_id=fid, stream_id=sid, mode=mode, hmac_on=int(slot is not None),
                              keyslot=slot or 0)

    s = cocotb.start_soon(sender())
    got = await tb.collect(len(tb.expected))
    await s
    tb.check(got)


@cocotb.test()
async def test_cpu_errors(dut):
    """Đường CPU: ghi khi FIFO đầy (cpu_full), last_keep > 4, beat đầu thiếu sof, hmac với slot chưa nạp."""
    tb = await start(dut, src_sel=1)
    # (1) FIFO CPU đầy: tắt en để FIFO không được rút, ghi CpuFifoDepth + 1 word
    await tb.enable(src_sel=1, en=0)
    msg = bytes(range(CPU_DEPTH * 4))
    await tb.apb_write(CPU_MSG_ID, 5)
    for i in range(CPU_DEPTH):
        last = i == CPU_DEPTH - 1
        await tb.apb_write(CPU_MSG_CTRL, int(i == 0) | (int(last) << 1) | (4 << 8) | (3 << 16))
        await tb.apb_write(CPU_DATA, int.from_bytes(msg[4 * i:4 * i + 4], "big"))
    assert await tb.apb_read(CPU_FIFO_LVL) == 0
    assert await tb.err_flags() == 0
    await tb.apb_write(CPU_DATA, 0xDEADBEEF)     # word thứ CpuFifoDepth+1 bị bỏ
    assert await tb.err_flags() == ERR_CPU_FULL
    await tb.apb_write(ERR_FLAGS, ERR_CPU_FULL)
    await tb.enable(src_sel=1, en=1)
    tb.expect(msg, 5, 3, FILE)
    tb.check(await tb.collect(1))
    # (2) last_keep = 5 → proto, message lỗi
    await tb.apb_write(CPU_MSG_ID, 6)
    await tb.apb_write(CPU_MSG_CTRL, 1 | 2 | (5 << 8) | (3 << 16))
    await tb.apb_write(CPU_DATA, 0x11223344)
    tb.expect_err(6, 3, FILE, 0)
    tb.check(await tb.collect(1))
    assert await tb.err_flags() == ERR_PROTO
    await tb.apb_write(ERR_FLAGS, ERR_PROTO)
    # (3) beat đầu không có sof: bị bỏ, đặt proto; message sau đúng
    await tb.apb_write(CPU_MSG_CTRL, 0 | 2 | (4 << 8) | (3 << 16))
    await tb.apb_write(CPU_DATA, 0x55667788)
    await ClockCycles(dut.clk_i, 20)
    assert await tb.err_flags() == ERR_PROTO
    await tb.apb_write(ERR_FLAGS, ERR_PROTO)
    assert (await tb.apb_read(RES_META)) >> 31 == 0
    m = b"after errors"
    tb.expect(m, 7, 3, FILE)
    await tb.send_cpu(m, frame_id=7, stream_id=3)
    tb.check(await tb.collect(1))
    # (4) hmac với slot chưa nạp
    await tb.send_cpu(b"abc", frame_id=8, stream_id=3, hmac_on=1, keyslot=3)
    tb.expect_err(8, 3, FILE, 1)
    tb.check(await tb.collect(1))
    assert await tb.err_flags() == ERR_KEYSLOT


# ============================================================================= TEST-CL5: ngẫu nhiên, backpressure
@cocotb.test()
async def test_random_gaps_and_backpressure(dut):
    """Nguồn nghỉ ngẫu nhiên và đọc kết quả chậm (FIFO kết quả đầy lên): đúng thứ tự, không mất, không treo."""
    tb = await start(dut, gap_prob=0.3)
    rng = random.Random(12)
    key = rand_bytes(rng, 33)
    await tb.load_key(0, key)
    items = []
    for fid in range(40):
        kind = rng.choice(["file", "file", "hmac", "video"])
        if kind == "video":
            m, mode, slot = rand_bytes(rng, rng.choice([100, CHUNK + 5, 2 * CHUNK, 3 * CHUNK + 77])), VIDEO720, None
        elif kind == "hmac":
            m, mode, slot = rand_bytes(rng, rng.randrange(0, 300)), FILE, 0
        else:
            m, mode, slot = rand_bytes(rng, rng.randrange(0, 500)), FILE, None
        tb.expect(m, fid, 8, mode, hmac_key=key if slot is not None else None)
        items.append((m, fid, 8, mode, slot))
    s = cocotb.start_soon(send_list(tb, items))
    full = False
    for _ in range(200):                          # không đọc: FIFO kết quả đầy, lane giữ kết quả, nguồn bị chặn
        await ClockCycles(dut.clk_i, 500)
        st = await tb.apb_read(STATUS)
        if (st >> 17) & 1:
            full = True
            break
    assert full, f"res_full phải = 1 khi không ai đọc (STATUS={st:#x})"
    got = await tb.collect(len(tb.expected), read_delay=400)
    await s
    tb.check(got)


# ============================================================================= TEST-CL8: soft_rst
@cocotb.test()
async def test_soft_rst(dut):
    """REQ-FUNC-009: hủy message đang chạy, xóa FIFO/cờ/bộ đếm, lane về 0, giữ keyring; nhận message mới ngay."""
    tb = await start(dut)
    rng = random.Random(13)
    key = rand_bytes(rng, 25)
    await tb.load_key(0, key)
    await tb.send_axis(b"x" * 10, frame_id=0, stream_id=1)              # đặt lane_q lệch khỏi 0
    await tb.send_axis(b"y" * 10, frame_id=0, stream_id=1)
    await tb.send_axis(b"z", frame_id=0, stream_id=1, hmac_on=1, keyslot=3)   # đặt cờ lỗi và một kết quả
    await ClockCycles(dut.clk_i, 300)
    assert (await tb.apb_read(RES_META)) >> 31 == 1                      # có kết quả chưa đọc
    big = rand_bytes(rng, 30000)
    s = cocotb.start_soon(tb.send_axis(big, frame_id=9, stream_id=1, mode=VIDEO720))
    await ClockCycles(dut.clk_i, 700)                                    # frame đang giữa chừng
    await tb.soft_reset()
    await s                                                              # phần dư của frame bị nuốt
    await ClockCycles(dut.clk_i, 200)
    assert (await tb.apb_read(RES_META)) >> 31 == 0
    assert await tb.err_flags() == 0
    assert await tb.apb_read(STATUS) & 0xFF == 0
    st = await tb.apb_read(KEY_STATUS)
    assert st & 1 == 1 and st & 0x100 == 0, hex(st)                      # keyring còn nguyên
    assert (await tb.apb_read(CTRL)) & 3 == 1                            # cấu hình giữ nguyên
    assert await tb.apb_read(PERF_BLOCKS) == 0
    items = []
    for fid, (n, mode, slot) in enumerate([(5, FILE, None), (CHUNK * 2 + 9, VIDEO720, None), (77, FILE, 0),
                                           (0, FILE, None), (300, FILE, None)]):
        m = rand_bytes(rng, n)
        tb.expect(m, fid, 2, mode, hmac_key=key if slot is not None else None)
        items.append((m, fid, 2, mode, slot))
    s = cocotb.start_soon(send_list(tb, items))
    got = await tb.collect(len(tb.expected))
    await s
    tb.check(got)
    # hủy mềm khi đang nạp key: không kẹt busy, slot đang nạp không hợp lệ, nạp lại được
    await tb.write_key(3, b"fresh key")
    await tb.apb_write(KEY_CMD, 1)
    await tb.soft_reset()
    await ClockCycles(dut.clk_i, 50)
    st = await tb.apb_read(KEY_STATUS)
    assert st & 0x100 == 0 and (st >> 3) & 1 == 0, hex(st)
    await tb.load_key(3, b"fresh key")
    tb.expect(b"after", 50, 2, FILE, hmac_key=b"fresh key")
    await tb.send_axis(b"after", frame_id=50, stream_id=2, hmac_on=1, keyslot=3)
    tb.check(await tb.collect(1))


# ============================================================================= TEST-CL9: PERF_*
@cocotb.test()
async def test_perf_counters(dut):
    """REQ-FUNC-010: PERF_BLOCKS = tổng block đã nén (kể cả ipad/opad và bước ngoài HMAC); PERF_CYCLES chỉ
    tăng khi có lane bận; cả hai xóa bởi soft_rst."""
    tb = await start(dut)
    rng = random.Random(14)
    key = rand_bytes(rng, 16)
    expect_blocks = 0
    await tb.load_key(1, key)
    expect_blocks += 2                                   # job ipad và opad (RAW, 1 block mỗi job)
    items = []
    for fid, (n, mode, slot) in enumerate([(0, FILE, None), (55, FILE, None), (56, FILE, None), (64, FILE, None),
                                           (200, FILE, 1), (0, FILE, 1), (CHUNK, VIDEO720, None),
                                           (CHUNK * 2 + 4000, VIDEO720, None), (0, VIDEO720, None)]):
        m = rand_bytes(rng, n)
        expect_blocks += model_blocks(m, mode, slot is not None)
        tb.expect(m, fid, 1, mode, hmac_key=key if slot is not None else None)
        items.append((m, fid, 1, mode, slot))
    s = cocotb.start_soon(send_list(tb, items))
    tb.check(await tb.collect(len(tb.expected)))
    await s
    await ClockCycles(dut.clk_i, 100)
    assert await tb.apb_read(PERF_BLOCKS) == expect_blocks
    c1 = await tb.apb_read(PERF_CYCLES)
    assert c1 >= 65 * expect_blocks // NUM_CORES, c1     # mỗi block ≥ 65 cycle, tối đa NumCores lane song song
    await ClockCycles(dut.clk_i, 200)
    assert await tb.apb_read(PERF_CYCLES) == c1          # nghỉ thì không tăng
    await tb.soft_reset()
    await ClockCycles(dut.clk_i, 5)
    assert await tb.apb_read(PERF_BLOCKS) == 0 and await tb.apb_read(PERF_CYCLES) == 0


# ============================================================================= TEST-CL7: thông lượng
@cocotb.test()
async def test_throughput_video(dut):
    """REQ-PERF-001, D42: đo cycle băm frame NCHUNKS (64) đoạn liên tục từ nguồn 1 word/cycle.
    n1 phải sát mô hình NCHUNKS * 4225 (65 block * 65 cycle); n4 phải đạt tỷ lệ ≥ 3,5 so với mô hình n1.
    Ghi results/sim/sha256_cluster/perf.csv."""
    tb = await start(dut)
    rng = random.Random(5)
    frame = rand_bytes(rng, NCHUNKS * CHUNK)
    tb.expect(frame, 1, 1, VIDEO720)
    t0 = cocotb.utils.get_sim_time("ns")
    s = cocotb.start_soon(tb.send_axis(frame, frame_id=1, stream_id=1, mode=VIDEO720))
    got = await tb.collect(NCHUNKS)
    await s
    cycles = round((cocotb.utils.get_sim_time("ns") - t0) / 20)
    tb.check(got)
    base = NCHUNKS * 4225                                # mô hình một lane: 65 block * 65 cycle mỗi đoạn
    bound = (NCHUNKS - 1) * 1024 + 4225 if NUM_CORES > 1 else base
    ratio = base / cycles
    dut._log.info("THROUGHPUT cores=%d cycles=%d model_n1=%d bound=%d ratio=%.3f", NUM_CORES, cycles, base,
                  bound, ratio)
    try:
        rev = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=REPO, capture_output=True,
                             text=True).stdout.strip()
    except OSError:
        rev = "?"
    out = REPO / "results" / "sim" / "sha256_cluster" / "perf.csv"
    out.parent.mkdir(parents=True, exist_ok=True)
    new = not out.is_file()
    with out.open("a", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh, lineterminator="\n")
        if new:
            w.writerow(["time", "commit", "sim", "num_cores", "in_fifo_depth", "nchunks", "cycles",
                        "model_n1_cycles", "ideal_bound_cycles", "ratio_vs_model_n1", "cmd"])
        w.writerow([dt.datetime.now().isoformat(timespec="seconds"), rev, cocotb.SIM_NAME, NUM_CORES, IN_DEPTH,
                    NCHUNKS, cycles, base, bound, f"{ratio:.3f}",
                    "make sim IP=sha256_cluster SUITE=full (test_throughput_video)"])
    if IN_DEPTH < 1024:
        return                                           # FIFO vào nhỏ: chỉ ghi số, không có ngưỡng
    if NUM_CORES == 1:
        assert base * 0.99 <= cycles <= base * 1.02, (cycles, base)
    else:
        assert cycles >= bound * 0.99, (cycles, bound)    # không thể nhanh hơn cận nguồn
        assert ratio >= 0.875 * NUM_CORES, (ratio, NUM_CORES)   # NumCores = 4 → ≥ 3,5
