"""Testbench cocotb cho rtl/sha/sha256_engine.sv (padder + core), giao tiếp AXI4-Stream 32 bit.

Kiểm chứng theo:
  - NIST CAVP SHA256ShortMsg/LongMsg: padding phần cứng cho mọi độ dài byte 0..6400
  - Mọi độ dài biên 0..200 byte (đủ các trường hợp 0x80 / độ dài rơi sang block mới)
  - Ngẫu nhiên: khoảng nghỉ tvalid ngẫu nhiên + backpressure res_ready ngẫu nhiên
  - HMAC qua INIT_LOAD + s_len_off=64 (trạng thái ipad/opad do mô hình tính, vai trò keyring):
    RFC 4231 và NIST CAVP HMAC [L=32]
  - proto_err khi tkeep sai quy ước
  - Chế độ RAW (msg_nopad_i, D39): nén đúng 1 block 64 byte không padding → trạng thái chuỗi;
    keyring tự tính ipad/opad, rồi dùng qua InitLoad cho HMAC (RFC 4231)
  - Thông lượng: cycle/block khi dữ liệu liên tục (đo giống cách đo secworks/OpenTitan)
"""
import hashlib
import hmac
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, ReadOnly, RisingEdge

import sha256_model as M
from nist_vectors import VEC_DIR, parse_rsp

INIT_CONT, INIT_IV, INIT_LOAD = 0, 1, 2


class EngineTb:
    def __init__(self, dut, gap_prob=0.0, ready_prob=1.0):
        self.dut = dut
        self.gap_prob = gap_prob
        self.ready_prob = ready_prob
        self.results = []
        self.res_times = []
        self.proto_errs = 0
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())

    async def reset(self):
        d = self.dut
        for s in ("msg_tvalid_i", "msg_tdata_i", "msg_tkeep_i", "msg_tlast_i", "msg_init_i", "msg_nopad_i", "msg_state_i", "msg_len_off_i"):
            getattr(d, s).value = 0
        d.res_ready_i.value = 1
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)
        cocotb.start_soon(self._monitor())
        cocotb.start_soon(self._ready_driver())

    async def _ready_driver(self):
        while True:
            self.dut.res_ready_i.value = 1 if random.random() < self.ready_prob else 0
            await RisingEdge(self.dut.clk_i)

    async def _monitor(self):
        d = self.dut
        while True:
            await RisingEdge(d.clk_i)
            await ReadOnly()
            if d.res_valid_o.value == 1 and d.res_ready_i.value == 1:
                self.results.append(int(d.res_digest_o.value).to_bytes(32, "big"))
                self.res_times.append(cocotb.utils.get_sim_time("ns"))
            if d.proto_err_o.value == 1:
                self.proto_errs += 1

    async def send_msg(self, msg: bytes, init=INIT_IV, state=0, len_off=0, bad_keep=False):
        """Gửi một message thành các beat 4 byte, byte đầu ở tdata[31:24]."""
        d = self.dut
        # Beat cuối mang 1..4 byte; message rỗng = một beat tlast với tkeep = 0000
        beats = [msg[i:i + 4] for i in range(0, len(msg), 4)] or [b""]
        for i, b in enumerate(beats):
            while self.gap_prob and random.random() < self.gap_prob:
                d.msg_tvalid_i.value = 0
                await RisingEdge(d.clk_i)
            last = i == len(beats) - 1
            d.msg_tvalid_i.value = 1
            d.msg_tdata_i.value = int.from_bytes(b.ljust(4, b"\x00"), "big")
            keep = (0xF0 >> len(b)) & 0xF
            if bad_keep and i == 0 and not last:
                keep = 0b0111
            d.msg_tkeep_i.value = keep
            d.msg_tlast_i.value = int(last)
            d.msg_init_i.value = init
            d.msg_nopad_i.value = 0
            d.msg_state_i.value = state
            d.msg_len_off_i.value = len_off
            for _ in range(20000):           # chặn treo vô hạn nếu engine deadlock
                await ReadOnly()
                rdy = d.msg_tready_o.value == 1
                await RisingEdge(d.clk_i)
                if rdy:
                    break
            else:
                raise TimeoutError("s_tready không lên trong 20000 cycle (deadlock?)")
        d.msg_tvalid_i.value = 0
        d.msg_tlast_i.value = 0

    async def send_raw(self, block: bytes, init=INIT_IV, state=0, tlast_at=15):
        """Message RAW: đúng 16 word, không padding. tlast_at = chỉ số word mang tlast (None = không có)."""
        assert len(block) == 64
        d = self.dut
        for i in range(16):
            while self.gap_prob and random.random() < self.gap_prob:
                d.msg_tvalid_i.value = 0
                await RisingEdge(d.clk_i)
            d.msg_tvalid_i.value = 1
            d.msg_tdata_i.value = int.from_bytes(block[4 * i:4 * i + 4], "big")
            d.msg_tkeep_i.value = 0xF
            d.msg_tlast_i.value = int(i == tlast_at)
            d.msg_init_i.value = init
            d.msg_nopad_i.value = 1
            d.msg_state_i.value = state
            d.msg_len_off_i.value = 0
            for _ in range(20000):
                await ReadOnly()
                rdy = d.msg_tready_o.value == 1
                await RisingEdge(d.clk_i)
                if rdy:
                    break
            else:
                raise TimeoutError("msg_tready không lên trong 20000 cycle (deadlock?)")
        d.msg_tvalid_i.value = 0
        d.msg_tlast_i.value = 0
        d.msg_nopad_i.value = 0

    async def wait_results(self, n, timeout=20000):
        for _ in range(timeout):
            if len(self.results) >= n:
                return
            await RisingEdge(self.dut.clk_i)
        raise TimeoutError(f"chỉ nhận {len(self.results)}/{n} kết quả")

    async def hash_msgs(self, msgs):
        base = len(self.results)
        for m in msgs:
            await self.send_msg(m)
        await self.wait_results(base + len(msgs))
        return self.results[base:base + len(msgs)]


@cocotb.test()
async def test_nist_cavp_short_long(dut):
    """NIST CAVP SHA256ShortMsg (65) + LongMsg (64): padding hoàn toàn bằng phần cứng."""
    tb = EngineTb(dut)
    await tb.reset()
    for f in ("SHA256ShortMsg.rsp", "SHA256LongMsg.rsp"):
        recs = parse_rsp(VEC_DIR / f)
        msgs = [bytes.fromhex(r["Msg"])[: int(r["Len"]) // 8] for r in recs]
        got = await tb.hash_msgs(msgs)
        for r, g in zip(recs, got):
            assert g.hex() == r["MD"], f"{f} Len={r['Len']}"
        dut._log.info("%s: %d/%d vector PASS", f, len(recs), len(recs))


@cocotb.test()
async def test_all_lengths_0_200(dut):
    """Mọi độ dài 0..200 byte: phủ đủ vị trí của byte 0x80 và trường hợp độ dài tràn sang block mới."""
    tb = EngineTb(dut)
    await tb.reset()
    msgs = [os.urandom(n) for n in range(201)]
    got = await tb.hash_msgs(msgs)
    for m, g in zip(msgs, got):
        assert g == hashlib.sha256(m).digest(), f"len={len(m)}"


@cocotb.test()
async def test_random_gaps_backpressure(dut):
    """400 message ngẫu nhiên, tvalid nghỉ ngẫu nhiên 30%, res_ready chỉ bật 40% thời gian."""
    random.seed(int(os.environ.get("SEED", "2")))
    tb = EngineTb(dut, gap_prob=0.3, ready_prob=0.4)
    await tb.reset()
    msgs = [os.urandom(random.choice([random.randint(0, 70), random.randint(0, 600)])) for _ in range(400)]
    got = await tb.hash_msgs(msgs)
    for m, g in zip(msgs, got):
        assert g == hashlib.sha256(m).digest(), f"len={len(m)}"
    assert tb.proto_errs == 0


def hmac_states(key: bytes):
    """Vai trò keyring: trạng thái sau khi nén K0⊕ipad và K0⊕opad (FIPS 198-1 §4)."""
    if len(key) > 64:
        key = hashlib.sha256(key).digest()
    k0 = key.ljust(64, b"\x00")
    s_i = M.compress(M.IV, bytes(b ^ 0x36 for b in k0))
    s_o = M.compress(M.IV, bytes(b ^ 0x5C for b in k0))
    return M.state_to_int(s_i), M.state_to_int(s_o)


async def hmac_engine(tb, key, msg):
    si, so = hmac_states(key)
    base = len(tb.results)
    await tb.send_msg(msg, init=INIT_LOAD, state=si, len_off=64)
    await tb.wait_results(base + 1)
    inner = tb.results[-1]
    await tb.send_msg(inner, init=INIT_LOAD, state=so, len_off=64)
    await tb.wait_results(base + 2)
    return tb.results[-1]


@cocotb.test()
async def test_hmac_rfc4231_and_cavp(dut):
    """HMAC-SHA-256: RFC 4231 case 1, 2 (giá trị trong RFC), case 6 (so với hmac của Python),
    và NIST CAVP HMAC.rsp [L=32] (75 vector)."""
    tb = EngineTb(dut)
    await tb.reset()
    rfc = [(b"\x0b" * 20, b"Hi There", "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"),
           (b"Jefe", b"what do ya want for nothing?", "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")]
    for k, m, want in rfc:
        assert (await hmac_engine(tb, k, m)).hex() == want
    k6, m6 = b"\xaa" * 131, b"Test Using Larger Than Block-Size Key - Hash Key First"
    assert await hmac_engine(tb, k6, m6) == hmac.new(k6, m6, hashlib.sha256).digest()
    recs = parse_rsp(VEC_DIR / "HMAC.rsp", section="[L=32]")
    for r in recs:
        tag = await hmac_engine(tb, bytes.fromhex(r["Key"]), bytes.fromhex(r["Msg"]))
        assert tag[: int(r["Tlen"])].hex() == r["Mac"], f"COUNT={r['Count']}"
    dut._log.info("HMAC: RFC 4231 + CAVP [L=32] %d vector PASS", len(recs))


@cocotb.test()
async def test_proto_err(dut):
    """Beat không phải cuối có tkeep != 1111 → proto_err."""
    tb = EngineTb(dut)
    await tb.reset()
    await tb.send_msg(os.urandom(20), bad_keep=True)
    await tb.wait_results(1)
    await ClockCycles(dut.clk_i, 2)
    assert tb.proto_errs == 1, tb.proto_errs


@cocotb.test()
async def test_throughput(dut):
    """Cycle/block khi dữ liệu liên tục: (T(20 block) - T(4 block)) / 16, giống cách đo các lõi tham chiếu.
    Thêm: nhiều message 1 block liên tiếp để thấy chi phí chuyển message."""
    tb = EngineTb(dut)
    await tb.reset()
    cyc = {}
    for nblk in (4, 20):
        m = os.urandom(64 * nblk - 9)            # +padding vừa đủ thành đúng nblk block
        assert len(M.blocks(m)) == nblk
        await RisingEdge(dut.clk_i)
        t0 = cocotb.utils.get_sim_time("ns")
        (g,) = await tb.hash_msgs([m])
        assert g == hashlib.sha256(m).digest()
        cyc[nblk] = (tb.res_times[-1] - t0) / 10
        dut._log.info("%d block: %d cycle (tính từ beat đầu tới khi có digest)", nblk, cyc[nblk])
    per = (cyc[20] - cyc[4]) / 16
    db = int(os.environ.get("PARAM_DoubleBuf", "1"))   # simflow xuất tham số HDL thành PARAM_<tên>
    dut._log.info("sha256_engine DoubleBuf=%d: %.1f cycle/block khi dữ liệu liên tục", db, per)
    # DoubleBuf=1: 1 cycle nhận + 64 round, cycle StFinal trùng cycle nhận block sau.
    # DoubleBuf=0: thêm 16 cycle nạp word vào w (cycle StFinal nạp được word đầu) → 81.
    assert per == (65 if db else 81), per

    msgs = [os.urandom(40) for _ in range(20)]  # mỗi message vừa 1 block
    t0 = cocotb.utils.get_sim_time("ns")
    got = await tb.hash_msgs(msgs)
    assert all(g == hashlib.sha256(m).digest() for m, g in zip(msgs, got))
    per_msg = (tb.res_times[-1] - tb.res_times[-20]) / 10 / 19
    dut._log.info("Message 1 block liên tiếp: %.1f cycle/message", per_msg)


@cocotb.test()
async def test_result_stall(dut):
    """res_ready = 0 kéo dài (500 cycle) trong khi gửi liên tiếp nhiều message ngắn/dài:
    engine phải giữ kết quả chưa đọc và chặn block cuối kế tiếp (pending), không mất/ghi đè digest.
    Cần cho DoubleBuf=0, nơi backpressure ngẫu nhiên hiếm khi ép được tình huống này."""
    tb = EngineTb(dut, ready_prob=0.0)
    await tb.reset()
    msgs = [os.urandom(n) for n in (3, 70, 0, 130, 10, 64, 55, 1)]
    base = len(tb.results)
    send = cocotb.start_soon(tb.hash_msgs(msgs))
    await ClockCycles(dut.clk_i, 500)
    assert len(tb.results) == base, "nhận kết quả khi res_ready = 0"
    tb.ready_prob = 1.0
    got = await send
    for m, g in zip(msgs, got):
        assert g == hashlib.sha256(m).digest(), f"len={len(m)}"


@cocotb.test()
async def test_raw_block(dut):
    """Chế độ RAW: digest = trạng thái chuỗi sau khi nén đúng 1 block (không padding)."""
    random.seed(int(os.environ.get("SEED", "11")))
    tb = EngineTb(dut, gap_prob=0.2, ready_prob=0.7)
    await tb.reset()
    # 1) init = IV: kết quả = nén 1 block từ IV (đúng thứ tự ipad/opad của keyring)
    for _ in range(8):
        blk = os.urandom(64)
        base = len(tb.results)
        await tb.send_raw(blk)
        await tb.wait_results(base + 1)
        assert tb.results[-1] == M.state_to_bytes(M.compress(M.IV, blk))
    # 2) init = LOAD với trạng thái bất kỳ
    st = tuple(random.getrandbits(32) for _ in range(8))
    blk = os.urandom(64)
    base = len(tb.results)
    await tb.send_raw(blk, init=INIT_LOAD, state=M.state_to_int(st))
    await tb.wait_results(base + 1)
    assert tb.results[-1] == M.state_to_bytes(M.compress(st, blk))
    # 3) xen kẽ RAW và message thường liên tiếp: cờ RAW không được dính sang message sau
    base = len(tb.results)
    blk = os.urandom(64)
    seq = [("raw", blk), ("msg", b"abc"), ("raw", blk[::-1]), ("msg", os.urandom(130)), ("msg", b"")]
    want = []
    for kind, m in seq:
        if kind == "raw":
            await tb.send_raw(m)
            want.append(M.state_to_bytes(M.compress(M.IV, m)))
        else:
            await tb.send_msg(m)
            want.append(hashlib.sha256(m).digest())
    await tb.wait_results(base + len(seq))
    assert tb.results[base:] == want
    assert tb.proto_errs == 0
    # 4) keyring thật: ipad/opad tính bằng chính engine rồi dùng cho HMAC (RFC 4231 case 2, 6)
    for key, msg in [(b"Jefe", b"what do ya want for nothing?"),
                     (b"\xaa" * 131, b"Test Using Larger Than Block-Size Key - Hash Key First")]:
        k0 = (hashlib.sha256(key).digest() if len(key) > 64 else key).ljust(64, b"\x00")
        base = len(tb.results)
        await tb.send_raw(bytes(b ^ 0x36 for b in k0))
        await tb.send_raw(bytes(b ^ 0x5C for b in k0))
        await tb.wait_results(base + 2)
        si, so = (int.from_bytes(r, "big") for r in tb.results[base:base + 2])
        await tb.send_msg(msg, init=INIT_LOAD, state=si, len_off=64)
        await tb.wait_results(base + 3)
        await tb.send_msg(tb.results[-1], init=INIT_LOAD, state=so, len_off=64)
        await tb.wait_results(base + 4)
        assert tb.results[-1] == hmac.new(key, msg, hashlib.sha256).digest()
    assert tb.proto_errs == 0


@cocotb.test()
async def test_raw_proto_err(dut):
    """RAW: tlast sai vị trí → proto_err, nhưng message vẫn đúng 16 word và kết quả vẫn đúng."""
    tb = EngineTb(dut)
    await tb.reset()
    blk = os.urandom(64)
    await tb.send_raw(blk, tlast_at=8)            # tlast sớm (word 8) và thiếu tlast ở word 15 → 2 lỗi
    await tb.wait_results(1)
    await ClockCycles(dut.clk_i, 3)
    assert tb.results[0] == M.state_to_bytes(M.compress(M.IV, blk))
    assert tb.proto_errs == 2, tb.proto_errs
    # sau lỗi, message thường kế tiếp vẫn đúng (không kẹt ở chế độ RAW)
    got = (await tb.hash_msgs([b"abc"]))[0]
    assert got == hashlib.sha256(b"abc").digest()
    assert tb.proto_errs == 2

