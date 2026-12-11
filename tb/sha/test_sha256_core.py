"""Testbench cocotb cho rtl/sha/sha256_core.sv

Kiểm chứng theo:
  - NIST CAVP SHA256ShortMsg.rsp / SHA256LongMsg.rsp (SHAVS §6.2, §6.3)
  - NIST CAVP SHA256Monte.rsp (SHAVS §6.4, Monte Carlo)  — bật bằng MONTE=1
  - NIST CAVP HMAC.rsp [L=32]  — HMAC qua chế độ INIT_LOAD (trạng thái ipad/opad tính sẵn)
  - RFC 4231 test case 1, 2, 6
  - Ngẫu nhiên so với hashlib, back-to-back và có khoảng nghỉ ngẫu nhiên
  - Thông lượng: đúng 65 cycle/block khi dữ liệu liên tục
"""
import hashlib
import hmac
import os
import random
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, ReadOnly, RisingEdge

import sha256_model as M

VEC_DIR = Path(__file__).resolve().parents[2] / "docs" / "references" / "test_vectors"
INIT_CONT, INIT_IV, INIT_LOAD = 0, 1, 2


# -----------------------------------------------------------------------------
# Đọc file .rsp của NIST CAVP
# -----------------------------------------------------------------------------
def parse_rsp(path, section=None):
    """Trả về list dict các bản ghi. Nếu có section (vd '[L=32]') thì chỉ lấy trong section đó."""
    recs, cur, in_sec = [], {}, section is None
    for line in Path(path).read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            if cur:
                if in_sec:
                    recs.append(cur)
                cur = {}
            continue
        if line.startswith("["):
            in_sec = section is None or line == section
            continue
        k, _, v = line.partition("=")
        cur[k.strip()] = v.strip()
    if cur and in_sec:
        recs.append(cur)
    return recs


# -----------------------------------------------------------------------------
# Driver / monitor
# -----------------------------------------------------------------------------
class Sha256Tb:
    def __init__(self, dut, gap_prob=0.0):
        self.dut = dut
        self.gap_prob = gap_prob
        self.results = []          # digest (int) mỗi khi out_valid
        self.accept_cycles = []    # cycle nhận block
        self.cycle = 0
        cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
        cocotb.start_soon(self._monitor())

    async def reset(self):
        d = self.dut
        d.in_valid.value = 0
        d.in_block.value = 0
        d.in_init.value = 0
        d.in_state.value = 0
        d.rst_n.value = 0
        await ClockCycles(d.clk, 3)
        d.rst_n.value = 1
        await RisingEdge(d.clk)

    async def _monitor(self):
        d = self.dut
        while True:
            await RisingEdge(d.clk)
            self.cycle += 1
            await ReadOnly()
            if d.rst_n.value == 1:
                if d.out_valid.value == 1:
                    self.results.append(int(d.digest.value))
                if d.in_valid.value == 1 and d.in_ready.value == 1:
                    self.accept_cycles.append(self.cycle)

    async def send_block(self, block: bytes, init: int, state: int = 0):
        d = self.dut
        while self.gap_prob and random.random() < self.gap_prob:
            d.in_valid.value = 0
            await RisingEdge(d.clk)
        d.in_block.value = int.from_bytes(block, "big")
        d.in_init.value = init
        d.in_state.value = state
        d.in_valid.value = 1
        # in_ready chỉ phụ thuộc trạng thái lõi → lấy mẫu ở ReadOnly trước cạnh clock;
        # nếu =1 thì handshake xảy ra ở cạnh kế tiếp.
        while True:
            await ReadOnly()
            ready = d.in_ready.value == 1
            await RisingEdge(d.clk)
            if ready:
                break
        d.in_valid.value = 0

    async def send_msg_blocks(self, blks, first_init=INIT_IV, state=0):
        for i, b in enumerate(blks):
            await self.send_block(b, first_init if i == 0 else INIT_CONT, state)

    async def wait_results(self, n, timeout=200000):
        for _ in range(timeout):
            if len(self.results) >= n:
                return
            await RisingEdge(self.dut.clk)
        raise TimeoutError(f"chỉ nhận {len(self.results)}/{n} kết quả")


async def hash_msgs(tb, msgs):
    """Băm lần lượt nhiều message, trả về digest cuối của từng message (bytes)."""
    base = len(tb.results)
    for m in msgs:
        await tb.send_msg_blocks(M.blocks(m))
    total = sum(len(M.blocks(m)) for m in msgs)
    await tb.wait_results(base + total)
    out, k = [], base
    for m in msgs:
        k += len(M.blocks(m))
        out.append(tb.results[k - 1].to_bytes(32, "big"))
    return out


# -----------------------------------------------------------------------------
# Tests
# -----------------------------------------------------------------------------
@cocotb.test()
async def test_nist_example_abc(dut):
    """Ví dụ 'abc' (1 block) và 'abcdbcde...nopq' (2 block) trong NIST example values."""
    tb = Sha256Tb(dut)
    await tb.reset()
    msgs = [b"abc", b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"]
    got = await hash_msgs(tb, msgs)
    assert got[0].hex() == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    assert got[1].hex() == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"


@cocotb.test()
async def test_nist_cavp_shortmsg(dut):
    """NIST CAVP SHA256ShortMsg.rsp: 65 vector, độ dài 0..512 bit."""
    tb = Sha256Tb(dut)
    await tb.reset()
    recs = parse_rsp(VEC_DIR / "SHA256ShortMsg.rsp")
    msgs = [bytes.fromhex(r["Msg"])[: int(r["Len"]) // 8] for r in recs]
    got = await hash_msgs(tb, msgs)
    for r, g in zip(recs, got):
        assert g.hex() == r["MD"], f"Len={r['Len']}"
    dut._log.info("ShortMsg: %d/%d vector PASS", len(recs), len(recs))


@cocotb.test()
async def test_nist_cavp_longmsg(dut):
    """NIST CAVP SHA256LongMsg.rsp: 64 vector, độ dài đến 51 200 bit."""
    tb = Sha256Tb(dut)
    await tb.reset()
    recs = parse_rsp(VEC_DIR / "SHA256LongMsg.rsp")
    msgs = [bytes.fromhex(r["Msg"]) for r in recs]
    got = await hash_msgs(tb, msgs)
    for r, g in zip(recs, got):
        assert g.hex() == r["MD"], f"Len={r['Len']}"
    dut._log.info("LongMsg: %d/%d vector PASS", len(recs), len(recs))


@cocotb.test(skip=os.environ.get("MONTE", "0") != "1")
async def test_nist_cavp_monte(dut):
    """NIST CAVP Monte Carlo (SHAVS §6.4): 100 checkpoint × 1000 vòng, mỗi vòng băm 96 byte."""
    tb = Sha256Tb(dut)
    await tb.reset()
    recs = parse_rsp(VEC_DIR / "SHA256Monte.rsp")
    seed = bytes.fromhex(recs[0]["Seed"])
    checks = [r for r in recs if "MD" in r]
    for j, rec in enumerate(checks):
        md = [seed, seed, seed]
        for _ in range(1000):
            msg = md[-3] + md[-2] + md[-1]
            (d,) = await hash_msgs(tb, [msg])
            md.append(d)
        tb.results.clear()
        seed = md[-1]
        assert seed.hex() == rec["MD"], f"COUNT={j}"
    dut._log.info("Monte Carlo: %d checkpoint PASS", len(checks))


@cocotb.test()
async def test_random_vs_hashlib(dut):
    """300 message ngẫu nhiên (0..400 byte), có khoảng nghỉ ngẫu nhiên giữa các block."""
    random.seed(int(os.environ.get("SEED", "1")))
    tb = Sha256Tb(dut, gap_prob=0.3)
    await tb.reset()
    msgs = [os.urandom(random.randint(0, 400)) for _ in range(300)]
    # thêm các độ dài biên của padding
    msgs += [os.urandom(n) for n in (55, 56, 57, 63, 64, 65, 119, 120, 127, 128)]
    got = await hash_msgs(tb, msgs)
    for m, g in zip(msgs, got):
        assert g == hashlib.sha256(m).digest(), f"len={len(m)}"


@cocotb.test()
async def test_init_load_matches_model(dut):
    """INIT_LOAD: trạng thái khởi tạo tùy ý, so từng block với mô hình (cả trạng thái trung gian)."""
    tb = Sha256Tb(dut)
    await tb.reset()
    for _ in range(20):
        st = tuple(random.getrandbits(32) for _ in range(8))
        blks = [os.urandom(64) for _ in range(random.randint(1, 4))]
        base = len(tb.results)
        await tb.send_msg_blocks(blks, first_init=INIT_LOAD, state=M.state_to_int(st))
        await tb.wait_results(base + len(blks))
        s = st
        for i, b in enumerate(blks):
            s = M.compress(s, b)
            assert tb.results[base + i] == M.state_to_int(s), f"block {i}"


async def hmac_sha256_dut(tb, key: bytes, msg: bytes) -> bytes:
    """HMAC-SHA-256 theo luồng của keyring: tính sẵn trạng thái ipad/opad bằng chính lõi,
    sau đó dùng INIT_LOAD cho phần inner và outer (FIPS 198-1 §4)."""
    if len(key) > 64:
        key = hashlib.sha256(key).digest()
    k0 = key.ljust(64, b"\x00")
    ipad = bytes(b ^ 0x36 for b in k0)
    opad = bytes(b ^ 0x5C for b in k0)

    async def run(blks, init, state=0):
        base = len(tb.results)
        await tb.send_msg_blocks(blks, first_init=init, state=state)
        await tb.wait_results(base + len(blks))
        return tb.results[-1]

    s_ipad = await run([ipad], INIT_IV)      # keyring: trạng thái sau K0⊕ipad
    s_opad = await run([opad], INIT_IV)      # keyring: trạng thái sau K0⊕opad
    # inner = H(ipad ‖ msg): padding tính cả 64 byte ipad đã nén
    inner_blks = M.blocks(b"\x00" * 64 + msg)[1:]
    inner = (await run(inner_blks, INIT_LOAD, s_ipad)).to_bytes(32, "big")
    outer_blks = M.blocks(b"\x00" * 64 + inner)[1:]
    return (await run(outer_blks, INIT_LOAD, s_opad)).to_bytes(32, "big")


@cocotb.test()
async def test_hmac_rfc4231(dut):
    """RFC 4231 test case 1, 2, 6 (khóa 20 B, 4 B, 131 B)."""
    tb = Sha256Tb(dut)
    await tb.reset()
    cases = [
        (b"\x0b" * 20, b"Hi There",
         "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"),
        (b"Jefe", b"what do ya want for nothing?",
         "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"),
        (b"\xaa" * 131, b"Test Using Larger Than Block-Size Key - Hash Key First", None),
    ]
    for i, (k, m, want) in enumerate(cases[:2]):
        assert (await hmac_sha256_dut(tb, k, m)).hex() == want, f"RFC4231 case {i+1}"
    # case 6: đối chiếu với thư viện hmac của Python (không chép tay chuỗi dài)
    k, m, _ = cases[2]
    assert await hmac_sha256_dut(tb, k, m) == hmac.new(k, m, hashlib.sha256).digest()


@cocotb.test()
async def test_hmac_nist_cavp(dut):
    """NIST CAVP HMAC.rsp, mục [L=32] (HMAC-SHA-256), lấy 30 vector đầu."""
    tb = Sha256Tb(dut)
    await tb.reset()
    recs = parse_rsp(VEC_DIR / "HMAC.rsp", section="[L=32]")[:30]
    for r in recs:
        tag = await hmac_sha256_dut(tb, bytes.fromhex(r["Key"]), bytes.fromhex(r["Msg"]))
        tlen = int(r["Tlen"])
        assert tag[:tlen].hex() == r["Mac"], f"COUNT={r['Count']}"
    dut._log.info("HMAC CAVP [L=32]: %d vector PASS", len(recs))


@cocotb.test()
async def test_throughput_back_to_back(dut):
    """Khi in_valid luôn bật, khoảng cách giữa 2 lần nhận block phải đúng 65 cycle."""
    tb = Sha256Tb(dut)
    await tb.reset()
    msgs = [os.urandom(64 * 8)]          # 8 block dữ liệu + 1 block padding
    got = await hash_msgs(tb, msgs)
    assert got[0] == hashlib.sha256(msgs[0]).digest()
    gaps = {b - a for a, b in zip(tb.accept_cycles, tb.accept_cycles[1:])}
    dut._log.info("Khoảng cách giữa các block: %s cycle", gaps)
    assert gaps == {65}, gaps
