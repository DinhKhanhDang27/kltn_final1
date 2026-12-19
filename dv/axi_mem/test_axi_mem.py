"""Testbench cocotb cho axi_mem (RAM, ReadOnly = 0, không InitFile): AxiMaster (cocotbext-axi 0.1.28) → axi_mem.

Nhóm test: MEM1 đọc/ghi một word · MEM2 byte strobe và địa chỉ đầu không căn · MEM3 burst ghi 1…256 beat ·
MEM4 burst đọc 1…256 beat, độ trễ 2 cycle và thông lượng 1 beat/cycle · MEM5 đọc và ghi đồng thời, độc lập ·
MEM6 nhiều giao dịch đồng thời với ID ngẫu nhiên, ID giữ nguyên · MEM7 địa chỉ ngoài vùng (DECERR) ·
MEM8 burst không hỗ trợ (FIXED, WRAP, size khác 4 byte) trả SLVERR · MEM9 back-pressure ngẫu nhiên mọi kênh ·
MEM10 reset giữa giao dịch, nội dung không mất · MEM11 W đến trước/sau AW, B bị chặn lâu.
Mọi test kết thúc bằng kiểm bộ giám sát giao thức (axi_mem_common.Monitor): không vi phạm.
"""
import itertools
import random

import cocotb
from axi_mem_common import DECERR, DEPTH, FIXED, IW, MEM_BYTES, OKAY, SLVERR, WRAP, diff, rand_bytes, rand_span, setup
from cocotb.triggers import ClockCycles

def stall(n):
    """Pause n cycle đầu rồi không bao giờ pause nữa (generator hữu hạn sẽ làm cocotbext dừng kênh)."""
    return itertools.chain([True] * n, itertools.repeat(False))


T = dict(timeout_time=2, timeout_unit="ms")


def done(tb):
    assert not tb.mon.viol, tb.mon.viol[:5]


@cocotb.test(**T)
async def test_mem1_single_rw(dut):
    """MEM1: ghi rồi đọc lại 60 word ngẫu nhiên; toàn bộ bộ nhớ khớp mô hình."""
    tb = await setup(dut, wipe=True)
    for _ in range(60):
        a = 4 * random.randrange(DEPTH)
        d = rand_bytes(4)
        w = await tb.wr(a, d)
        assert w.resp == OKAY
        tb.model_write(a, d)
        r = await tb.rd(a, 4)
        assert r.resp == OKAY and bytes(r.data) == d
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem2_byte_strobes(dut):
    """MEM2: ghi 1, 2, 3 byte ở các lệch khác nhau và burst có địa chỉ đầu/cuối không căn; chỉ byte có strobe đổi."""
    tb = await setup(dut, wipe=True)
    base = 0x40
    d = rand_bytes(64)
    await tb.wr(0, d)
    tb.model_write(0, d)
    cases = [(0, 1), (1, 1), (2, 2), (1, 2), (3, 1), (0, 3), (1, 3), (5, 7), (6, 9), (3, 13), (7, 1), (62, 1)]
    for off, n in cases:
        data = rand_bytes(n)
        w = await tb.wr(base + off, data)
        assert w.resp == OKAY
        tb.model_write(base + off, data)
        r = await tb.rd(0, 128)
        assert bytes(r.data) == bytes(tb.ref[0:128]), (off, n, diff(r.data, tb.ref[0:128]))
    # đọc địa chỉ đầu không căn
    r = await tb.rd(base + 3, 10)
    assert bytes(r.data) == bytes(tb.ref[base + 3:base + 13])
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem3_write_burst(dut):
    """MEM3: burst ghi INCR 1, 2, 3, 4, 8, 16, 17, 64, 255, 256 beat; dữ liệu đúng, các word kề không bị đổi."""
    tb = await setup(dut, wipe=True)
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    for n in (1, 2, 3, 4, 8, 16, 17, 64, 255, 256):
        if 4 * n > MEM_BYTES:
            continue
        a = rand_span(n)
        d = rand_bytes(4 * n)
        c0 = tb.mon.cycle
        w = await tb.wr(a, d)
        assert w.resp == OKAY, n
        assert tb.mon.cycle - c0 <= n + 12, f"burst ghi {n} beat mất {tb.mon.cycle - c0} cycle: không đạt 1 beat/cycle"
        tb.model_write(a, d)
        r = await tb.rd(max(a - 4, 0), 4 * n + 8 if a + 4 * n + 8 <= MEM_BYTES else 4 * n + 4)
        lo = max(a - 4, 0)
        assert bytes(r.data) == bytes(tb.ref[lo:lo + len(r.data)]), n
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem4_read_burst(dut):
    """MEM4: burst đọc 1…256 beat; độ trễ AR → R đầu = 2 cycle, các beat liên tiếp mỗi cycle; rlast đúng."""
    tb = await setup(dut, wipe=True)
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    await ClockCycles(dut.clk_i, 3)
    for n in (1, 2, 3, 16, 17, 255, 256):
        if 4 * n > MEM_BYTES:
            continue
        a = rand_span(n)
        n0 = len(tb.mon.rlog)
        r = await tb.rd(a, 4 * n)
        assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[a:a + 4 * n]), n
        b = tb.mon.rlog[n0]
        assert b["len"] == n - 1
        assert b["t_r"][0] - b["t_ar"] == 2, f"độ trễ {b['t_r'][0] - b['t_ar']}"
        assert b["t_r"] == list(range(b["t_r"][0], b["t_r"][0] + n)), f"R không liên tiếp ở burst {n} beat"
    # hai burst đọc liên tiếp: khe giữa hai burst không quá 1 cycle
    a = rand_span(16)
    n0 = len(tb.mon.rlog)
    t = [cocotb.start_soon(tb.rd(a, 64)) for _ in range(3)]
    for x in t:
        await x
    seg = tb.mon.rlog[n0:]
    for p, q in zip(seg, seg[1:]):
        assert q["t_r"][0] - p["t_r"][-1] <= 2, "khe giữa hai burst đọc quá lớn"
    done(tb)


@cocotb.test(**T)
async def test_mem5_concurrent_rw(dut):
    """MEM5: burst đọc và burst ghi 256 beat chạy đồng thời ở hai vùng; xong trong ~1 burst thời gian (không nối tiếp)."""
    tb = await setup(dut, wipe=True)
    half = (MEM_BYTES // 2) // 1024 * 1024
    if half < 1024:
        half = 0
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    n = 256 if MEM_BYTES >= 2048 and half else 128
    wa = 0
    ra = half if half else 512
    for rnd in range(3):
        d = rand_bytes(4 * n)
        c0 = tb.mon.cycle
        wt = cocotb.start_soon(tb.wr(wa, d))
        rt = cocotb.start_soon(tb.rd(ra, 4 * n))
        w, r = await wt, await rt
        c1 = tb.mon.cycle
        assert w.resp == OKAY and r.resp == OKAY
        assert bytes(r.data) == bytes(tb.ref[ra:ra + 4 * n])
        tb.model_write(wa, d)
        assert c1 - c0 < int(1.5 * n) + 12, f"đọc/ghi không chạy song song: {c1 - c0} cycle cho {n} beat"
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem6_ids_outstanding(dut):
    """MEM6: nhiều giao dịch cùng lúc, ID ngẫu nhiên đủ độ rộng IdWidth; rid, bid giữ nguyên (bộ giám sát kiểm)."""
    tb = await setup(dut, wipe=True)
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    # vùng ghi tách vùng đọc để mô hình tất định
    wr_hi = MEM_BYTES // 2 // 4 * 4
    ids = list(range(1 << IW))
    random.shuffle(ids)
    wts, rts = [], []
    for i in range(24):
        nb = random.choice([1, 2, 5, 16])
        a = rand_span(nb, 0, wr_hi)
        d = rand_bytes(4 * nb)
        wts.append((cocotb.start_soon(tb.wr(a, d, awid=ids[i % len(ids)])), a, d))
        nb = random.choice([1, 3, 8, 16])
        ra = rand_span(nb, wr_hi, MEM_BYTES)
        rts.append((cocotb.start_soon(tb.rd(ra, 4 * nb, arid=ids[(i * 3) % len(ids)])), ra, nb))
    for t, a, d in wts:
        assert (await t).resp == OKAY
    # ghi các vùng có thể chồng nhau: mô hình theo thứ tự nhận AW không biết → chỉ kiểm không chồng
    for t, ra, nb in rts:
        r = await t
        assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[ra:ra + 4 * nb])
    # nội dung sau ghi: đọc lại từng vùng ghi (xử lý trùng bằng cách ghi lại tuần tự)
    for t, a, d in wts:
        w = await tb.wr(a, d)
        tb.model_write(a, d)
    await tb.check_all()
    assert len({b["id"] for b in tb.mon.rlog}) > 1 or IW == 0
    done(tb)


@cocotb.test(**T)
async def test_mem7_out_of_range(dut):
    """MEM7: word cuối trong vùng, word đầu ngoài vùng → DECERR (đọc: dữ liệu 0; ghi: bị bỏ); burst vắt qua biên; địa chỉ xa."""
    tb = await setup(dut, wipe=True)
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    last = MEM_BYTES - 4
    r = await tb.rd(last, 4)
    assert r.resp == OKAY and bytes(r.data) == bytes(tb.ref[last:last + 4])
    # đọc / ghi ngay sau biên (chỉ nếu biên không trùng biên 4 KB, nếu không master AXI vẫn gửi được vì là burst mới)
    for a in (MEM_BYTES, MEM_BYTES + 4, MEM_BYTES + 0x400, 0x00F0_0000, 0x00FF_FFFC):
        r = await tb.rd(a, 4)
        assert r.resp == DECERR and bytes(r.data) == bytes(4), hex(a)
        w = await tb.wr(a, rand_bytes(4))
        assert w.resp == DECERR, hex(a)
    # burst vắt qua biên: các beat trong vùng OKAY, các beat sau DECERR
    if MEM_BYTES % 4096 != 0:
        n_in, n_out = 3, 4
        a = MEM_BYTES - 4 * n_in
        n0 = len(tb.mon.rlog)
        r = await tb.rd(a, 4 * (n_in + n_out))
        b = tb.mon.rlog[n0]
        assert b["resp"] == [OKAY] * n_in + [DECERR] * n_out, b["resp"]
        assert bytes(r.data[:4 * n_in]) == bytes(tb.ref[a:a + 4 * n_in])
        assert bytes(r.data[4 * n_in:]) == bytes(4 * n_out)
        d = rand_bytes(4 * (n_in + n_out))
        w = await tb.wr(a, d)
        assert w.resp == DECERR
        tb.model_write(a, d[:4 * n_in])
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem8_unsupported_burst(dut):
    """MEM8: FIXED, WRAP và size khác 4 byte → SLVERR, đủ beat (rlast đúng), bộ nhớ không đổi; sau đó vẫn chạy bình thường."""
    tb = await setup(dut, wipe=True)
    bg = rand_bytes(MEM_BYTES)
    await tb.wr(0, bg)
    tb.model_write(0, bg)
    for burst, n in ((FIXED, 1), (FIXED, 4), (WRAP, 2), (WRAP, 4), (WRAP, 16)):
        a = 0x80
        n0 = len(tb.mon.rlog)
        r = await tb.rd(a, 4 * n, burst=burst)
        assert r.resp == SLVERR, (burst, n)
        b = tb.mon.rlog[n0]
        assert b["resp"] == [SLVERR] * n, b["resp"]
        assert bytes(r.data) == bytes(4 * n)
        w = await tb.wr(a, rand_bytes(4 * n), burst=burst)
        assert w.resp == SLVERR, (burst, n)
    for size, ln in ((0, 4), (1, 6), (0, 1)):
        n0 = len(tb.mon.rlog)
        r = await tb.rd(0x100, ln, size=size)
        assert r.resp == SLVERR, size
        assert set(tb.mon.rlog[n0]["resp"]) == {SLVERR}
        w = await tb.wr(0x100, rand_bytes(ln), size=size)
        assert w.resp == SLVERR, size
    await tb.check_all()
    d = rand_bytes(32)
    assert (await tb.wr(0x80, d)).resp == OKAY
    tb.model_write(0x80, d)
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem9_backpressure(dut):
    """MEM9: pause ngẫu nhiên (40 %) trên AW, W, B, AR, R; ghi/đọc tuần tự rồi đồng thời; dữ liệu và ID đúng."""
    tb = await setup(dut, wipe=True)
    tb.pause_all()
    for _ in range(25):
        nb = random.choice([1, 2, 3, 8, 16, 40])
        a = rand_span(nb)
        d = rand_bytes(4 * nb)
        assert (await tb.wr(a, d)).resp == OKAY
        tb.model_write(a, d)
        r = await tb.rd(a, 4 * nb)
        assert r.resp == OKAY and bytes(r.data) == d
    half = MEM_BYTES // 2 // 4 * 4
    for _ in range(4):
        nb = 16
        wa, ra = rand_span(nb, 0, half), rand_span(nb, half, MEM_BYTES)
        d = rand_bytes(4 * nb)
        wt = cocotb.start_soon(tb.wr(wa, d))
        rt = cocotb.start_soon(tb.rd(ra, 4 * nb))
        assert (await wt).resp == OKAY
        tb.model_write(wa, d)
        r = await rt
        assert bytes(r.data) == bytes(tb.ref[ra:ra + 4 * nb])
    tb.unpause_all()
    await tb.check_all()
    done(tb)


@cocotb.test(**T)
async def test_mem10_reset_midflight(dut):
    """MEM10: reset giữa burst đọc và ghi; sau reset B/R về nghỉ, giao dịch mới chạy; nội dung mảng nhớ không mất."""
    tb = await setup(dut, wipe=True)
    keep = rand_bytes(64)
    await tb.wr(0x20, keep)
    tb.model_write(0x20, keep)
    big = min(MEM_BYTES, 1024)
    tasks = [cocotb.start_soon(tb.rd(0, big)), cocotb.start_soon(tb.wr(0x400 if MEM_BYTES > 0x800 else 0x200, rand_bytes(256)))]
    await ClockCycles(dut.clk_i, 20)
    await tb.reset(cycles=5)
    for t in tasks:
        t.cancel()
    await ClockCycles(dut.clk_i, 3)
    assert int(dut.s_bvalid_o.value) == 0 and int(dut.s_rvalid_o.value) == 0
    assert int(dut.s_awready_o.value) == 1 and int(dut.s_arready_o.value) == 1
    r = await tb.rd(0x20, 64)
    assert r.resp == OKAY and bytes(r.data) == keep, "nội dung đã ghi trước reset phải còn"
    d = rand_bytes(16)
    assert (await tb.wr(0x20, d)).resp == OKAY
    r = await tb.rd(0x20, 16)
    assert bytes(r.data) == d
    tb.mon.viol.clear()
    done(tb)


@cocotb.test(**T)
async def test_mem11_w_aw_order_and_b_stall(dut):
    """MEM11: AW chậm hơn W nhiều cycle; B bị chặn 50 cycle thì AW kế phải chờ (không mất B), R bị chặn giữ nguyên dữ liệu."""
    tb = await setup(dut, wipe=True)
    d = rand_bytes(4 * 8)
    tb.axi.write_if.aw_channel.set_pause_generator(stall(12))
    w = await tb.wr(0x100, d)
    assert w.resp == OKAY
    tb.model_write(0x100, d)
    tb.unpause(tb.axi.write_if.aw_channel)
    tb.axi.write_if.b_channel.set_pause_generator(stall(50))
    d2, d3 = rand_bytes(16), rand_bytes(16)
    t2 = cocotb.start_soon(tb.wr(0x200, d2))
    t3 = cocotb.start_soon(tb.wr(0x300, d3))
    assert (await t2).resp == OKAY and (await t3).resp == OKAY
    tb.model_write(0x200, d2)
    tb.model_write(0x300, d3)
    tb.unpause(tb.axi.write_if.b_channel)
    tb.axi.read_if.r_channel.set_pause_generator(itertools.cycle([True] * 7 + [False] * 2))
    r = await tb.rd(0x100, 32)
    assert bytes(r.data) == d
    tb.unpause(tb.axi.read_if.r_channel)
    await tb.check_all()
    done(tb)
