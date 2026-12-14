"""Testbench cocotb cho gpio (BLK-GPIO-001, D50, D63) — bộ TEST-GPIO1…GPIO8.

Hai lớp kiểm chứng:
  1. Bảng điểm theo cycle (`Scoreboard`): mỗi cạnh clock so gpio_out_o, irq_o và (khi có giao dịch APB ở pha
     ACCESS) prdata/pslverr với mô hình Python độc lập `gpio_model.GpioModel`.
  2. Khẳng định trực tiếp bằng giá trị cụ thể lấy từ SPEC (độ trễ đồng bộ 3 cycle, quy tắc chấp nhận của bộ
     lọc, set thắng w1c, giá trị reset...), để lỗi chung của RTL và mô hình không lọt qua.
Không có chuẩn chính thức cho GPIO; xem SPEC mục "Mô hình tham chiếu".
Tham số (NumOut, NumIn) lấy từ biến môi trường PARAM_* do simflow xuất.
"""
import os
import random

import cocotb
from apb_master import ApbMaster, apb_pack
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
from gpio_model import OFFS, GpioModel

NUM_OUT = int(os.environ.get("PARAM_NumOut", "32"))
NUM_IN = int(os.environ.get("PARAM_NumIn", "32"))
OMASK = (1 << NUM_OUT) - 1
IMASK = (1 << NUM_IN) - 1
M32 = 0xFFFFFFFF

DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL, DATA_OUT_RB = 0x00, 0x04, 0x08, 0x0C, 0x10
DATA_IN, RISE_EN, FALL_EN, STATUS, INTR_EN = 0x14, 0x18, 0x1C, 0x20, 0x24
FILTER_EN, FILTER_CYCLES, CFG = 0x28, 0x2C, 0x30
SEED = int(os.environ.get("GPIO_SEED", "1"))


class Scoreboard:
    """Chạy ở sườn xuống: lấy mẫu đầu vào đã ổn định, so đầu ra với mô hình, rồi bước mô hình một cạnh."""

    def __init__(self, dut, model):
        self.dut, self.model = dut, model
        self.cycles = 0
        self.checked_reads = 0
        self.task = cocotb.start_soon(self.run())

    def stop(self):
        self.task.cancel()

    @staticmethod
    def decode(req):
        psel, penable, pwrite = (req >> 73) & 1, (req >> 72) & 1, (req >> 71) & 1
        if not (psel and penable):
            return None
        addr, data, strb = (req >> 39) & M32, (req >> 7) & M32, (req >> 3) & 0xF
        return ("w", addr, data, strb) if pwrite else ("r", addr)

    async def run(self):
        d, m = self.dut, self.model
        while True:
            await FallingEdge(d.clk_i)
            if int(d.rst_ni.value) == 0:
                m.reset()
            pin = int(d.gpio_in_i.value)
            acc = self.decode(int(d.apb_req_i.value))
            where = f"cycle {self.cycles}"
            assert int(d.gpio_out_o.value) == m.gpio_out(), \
                f"{where}: gpio_out_o = {int(d.gpio_out_o.value):#x}, mô hình {m.gpio_out():#x}"
            assert int(d.irq_o.value) == m.irq(), f"{where}: irq_o = {int(d.irq_o.value)}, mô hình {m.irq()}"
            if acc is not None and int(d.rst_ni.value):
                rsp = int(d.apb_rsp_o.value)
                rdata, err = m.peek(acc)
                assert (rsp >> 33) & 1 == 1, f"{where}: pready = 0"
                assert rsp & 1 == err, f"{where}: pslverr = {rsp & 1}, mô hình {err} ({acc})"
                if acc[0] == "r":
                    got = (rsp >> 1) & M32
                    assert got == rdata, f"{where}: đọc {acc[1]:#x} = {got:#x}, mô hình {rdata:#x}"
                    self.checked_reads += 1
            m.step(pin, acc if int(d.rst_ni.value) else None)
            self.cycles += 1


class Tb:
    def __init__(self, dut):
        self.dut = dut
        self.apb = ApbMaster(dut)
        self.model = GpioModel(NUM_OUT, NUM_IN)
        self.pins = 0
        cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())
        self.sb = None

    async def reset(self):
        d = self.dut
        self.apb.idle()
        self.pins = 0
        d.gpio_in_i.value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        if self.sb is None:
            self.sb = Scoreboard(d, self.model)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)

    def drive(self, v):
        self.pins = v & IMASK
        self.dut.gpio_in_i.value = self.pins

    def finish(self):
        self.sb.stop()

    async def w(self, addr, data, **kw):
        await self.apb.write(addr, data, **kw)

    async def r(self, addr, **kw):
        return await self.apb.read(addr, **kw)

    async def cycles(self, n):
        await ClockCycles(self.dut.clk_i, n)

    async def irq_after_drive(self, value, limit=40):
        """Đặt chân ngay sau một cạnh; trả về số cạnh clock cho tới khi irq_o = 1 (None nếu quá `limit`)."""
        await RisingEdge(self.dut.clk_i)
        self.drive(value)
        for n in range(1, limit + 1):
            await RisingEdge(self.dut.clk_i)
            await ReadOnly()
            if int(self.dut.irq_o.value):
                await FallingEdge(self.dut.clk_i)
                return n
            await FallingEdge(self.dut.clk_i)
        return None


async def start(dut):
    tb = Tb(dut)
    await tb.reset()
    return tb


# =============================================================================================== GPIO1
@cocotb.test()
async def test_reset_and_cfg(dut):
    """TEST-GPIO1: giá trị reset, CFG, ghi/đọc từng thanh ghi, wo đọc ra 0, ro bỏ qua ghi, lỗi bus."""
    tb = await start(dut)
    assert int(dut.gpio_out_o.value) == 0 and int(dut.irq_o.value) == 0
    for name in ("DATA_OUT", "OUT_SET", "OUT_CLR", "OUT_TGL", "DATA_OUT_RB", "DATA_IN", "INTR_RISE_EN",
                 "INTR_FALL_EN", "INTR_STATUS", "INTR_EN", "FILTER_EN", "FILTER_CYCLES"):
        assert await tb.r(OFFS[name]) == 0, f"{name} phải reset về 0"
    assert await tb.r(CFG) == NUM_OUT | (NUM_IN << 8)
    # thanh ghi rw: ghi rồi đọc lại, từng thanh ghi độc lập (mẫu đi bit và mẫu bù)
    for addr, width in ((RISE_EN, 32), (FALL_EN, 32), (INTR_EN, 32), (FILTER_EN, 32), (FILTER_CYCLES, 20)):
        full = (1 << width) - 1
        for v in [1 << b for b in range(width)] + [0, full, 0x5555_5555 & full, 0xAAAA_AAAA & full]:
            await tb.w(addr, v)
            assert await tb.r(addr) == v, f"thanh ghi {addr:#x}: ghi {v:#x}"
        await tb.w(addr, 0)
    # các thanh ghi rw không ảnh hưởng nhau
    vals = {RISE_EN: 0x1111_1111, FALL_EN: 0x2222_2222, INTR_EN: 0x4444_4444, FILTER_EN: 0x8888_8888,
            FILTER_CYCLES: 0x0_ABCD}
    for a, v in vals.items():
        await tb.w(a, v)
    for a, v in vals.items():
        assert await tb.r(a) == v
    # bit 31:20 của FILTER_CYCLES không tồn tại
    await tb.w(FILTER_CYCLES, 0xFFFF_FFFF)
    assert await tb.r(FILTER_CYCLES) == 0xFFFFF
    # wo đọc ra 0 sau khi ghi
    for a in (DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL):
        await tb.w(a, 0)
        await tb.w(a, 0xFFFF_FFFF)
        assert await tb.r(a) == 0
    await tb.w(DATA_OUT, 0)
    # ro: ghi bị bỏ qua, không lỗi
    for a in (DATA_OUT_RB, DATA_IN, CFG):
        before = await tb.r(a)
        await tb.w(a, 0xFFFF_FFFF)
        assert await tb.r(a) == before
    # lỗi bus: địa chỉ không có thanh ghi, lệch hàng, ghi một phần byte; không đổi trạng thái
    await tb.w(RISE_EN, 0x1234_5678)
    for bad in (0x34, 0x38, 0x3C):
        await tb.w(bad, 0xFFFF_FFFF, expect_err=True)
        assert await tb.r(bad, expect_err=True) == 0
    await tb.w(RISE_EN + 1, 0xFFFF_FFFF, expect_err=True)
    assert await tb.r(RISE_EN + 2, expect_err=True) == 0
    await tb.w(RISE_EN, 0xFFFF_FFFF, strb=0x7, expect_err=True)
    await tb.w(OUT_SET, 0xFFFF_FFFF, strb=0x3, expect_err=True)
    await tb.cycles(4)
    assert await tb.r(RISE_EN) == 0x1234_5678
    assert int(dut.gpio_out_o.value) == 0
    tb.finish()


@cocotb.test()
async def test_reset_clears_state(dut):
    """TEST-GPIO1: reset giữa chừng xóa đầu ra, cờ ngắt, mặt nạ, bộ lọc và đồng bộ."""
    tb = await start(dut)
    await tb.w(DATA_OUT, 0xFFFF_FFFF)
    for a in (RISE_EN, FALL_EN, INTR_EN, FILTER_EN):
        await tb.w(a, M32)
    await tb.w(FILTER_CYCLES, 7)
    tb.drive(IMASK)
    await tb.cycles(20)
    await tb.w(RISE_EN, 0)
    tb.drive(0)
    await tb.cycles(20)
    assert await tb.r(STATUS) == IMASK
    await tb.reset()
    assert int(dut.gpio_out_o.value) == 0 and int(dut.irq_o.value) == 0
    for a in (DATA_OUT_RB, DATA_IN, RISE_EN, FALL_EN, STATUS, INTR_EN, FILTER_EN, FILTER_CYCLES):
        assert await tb.r(a) == 0, f"{a:#x} sau reset giữa chừng"
    tb.finish()


# =============================================================================================== GPIO2
@cocotb.test()
async def test_output_ops_directed(dut):
    """TEST-GPIO2: DATA_OUT / OUT_SET / OUT_CLR / OUT_TGL, nguyên tử và giữ nguyên các bit không chọn."""
    tb = await start(dut)
    om = OMASK
    await tb.w(DATA_OUT, 0xA5A5_5A5A)
    await tb.cycles(1)
    exp = 0xA5A5_5A5A & om
    assert int(dut.gpio_out_o.value) == exp and await tb.r(DATA_OUT_RB) == exp
    await tb.w(OUT_SET, 0x0000_FF00)
    exp |= 0xFF00 & om
    assert await tb.r(DATA_OUT_RB) == exp
    await tb.w(OUT_CLR, 0x00FF_0F00)
    exp &= ~0x00FF_0F00 & om
    assert await tb.r(DATA_OUT_RB) == exp
    await tb.w(OUT_TGL, 0xF0F0_F0F0)
    exp ^= 0xF0F0_F0F0 & om
    assert await tb.r(DATA_OUT_RB) == exp
    await tb.w(OUT_TGL, 0xF0F0_F0F0)
    exp ^= 0xF0F0_F0F0 & om
    assert await tb.r(DATA_OUT_RB) == exp
    # mask 0 không đổi gì
    for a in (OUT_SET, OUT_CLR, OUT_TGL):
        await tb.w(a, 0)
        assert await tb.r(DATA_OUT_RB) == exp
    # DATA_OUT thay toàn bộ (cả bit 1 → 0)
    await tb.w(DATA_OUT, 0)
    assert await tb.r(DATA_OUT_RB) == 0
    # từng bit riêng lẻ qua SET rồi TGL rồi CLR
    for b in range(NUM_OUT):
        await tb.w(OUT_SET, 1 << b)
        assert await tb.r(DATA_OUT_RB) == 1 << b
        await tb.w(OUT_TGL, 1 << b)
        assert await tb.r(DATA_OUT_RB) == 0
        await tb.w(OUT_TGL, 1 << b)
        await tb.w(OUT_CLR, 1 << b)
        assert await tb.r(DATA_OUT_RB) == 0
    # bit trên NumOut bị bỏ, đọc lại bằng 0
    await tb.w(DATA_OUT, M32)
    assert await tb.r(DATA_OUT_RB) == om
    # độ trễ: gpio_out_o đổi sau cạnh ACCESS đúng 1 cạnh nữa (qe của reggen)
    # độ trễ: gpio_out_o đổi sau cạnh ACCESS + 1 cạnh (xung qe của reggen rồi cập nhật out_q)
    await tb.w(DATA_OUT, 0)
    await tb.cycles(2)
    await RisingEdge(dut.clk_i)
    dut.apb_req_i.value = apb_pack(1, 0, 1, OUT_SET, 1)
    await RisingEdge(dut.clk_i)                      # SETUP được lấy mẫu
    dut.apb_req_i.value = apb_pack(1, 1, 1, OUT_SET, 1)
    await RisingEdge(dut.clk_i)                      # ACCESS được lấy mẫu
    dut.apb_req_i.value = 0
    await ReadOnly()
    assert int(dut.gpio_out_o.value) & 1 == 0, "ngay sau cạnh ACCESS chưa đổi"
    await RisingEdge(dut.clk_i)
    await ReadOnly()
    assert int(dut.gpio_out_o.value) & 1 == 1, "một cạnh sau ACCESS phải đổi"
    await FallingEdge(dut.clk_i)
    tb.finish()


@cocotb.test()
async def test_output_ops_random(dut):
    """TEST-GPIO2: chuỗi lệnh ngẫu nhiên, so từng lần đọc lại với phép tính Python tại chỗ."""
    tb = await start(dut)
    rng = random.Random(SEED)
    exp = 0
    for _ in range(600):
        op = rng.choice(("set", "clr", "tgl", "out"))
        pick = rng.choice((lambda: rng.getrandbits(32), lambda: 1 << rng.randrange(32),
                           lambda: rng.getrandbits(32) & rng.getrandbits(32) & rng.getrandbits(32)))
        v = pick()
        if op == "out":
            await tb.w(DATA_OUT, v)
            exp = v & OMASK
        elif op == "set":
            await tb.w(OUT_SET, v)
            exp |= v & OMASK
        elif op == "clr":
            await tb.w(OUT_CLR, v)
            exp &= ~v & OMASK
        else:
            await tb.w(OUT_TGL, v)
            exp ^= v & OMASK
        if rng.random() < 0.5:
            assert await tb.r(DATA_OUT_RB) == exp
    assert await tb.r(DATA_OUT_RB) == exp
    assert int(dut.gpio_out_o.value) == exp
    tb.finish()


# =============================================================================================== GPIO3
@cocotb.test()
async def test_input_sync_latency(dut):
    """TEST-GPIO3: chân → DATA_IN qua 2 FF; irq lên đúng 3 cạnh sau khi chân đổi; chân ngoài NumIn đọc 0."""
    tb = await start(dut)
    await tb.w(RISE_EN, 1)
    await tb.w(INTR_EN, 1)
    n = await tb.irq_after_drive(1)
    assert n == 3, f"độ trễ chân→irq = {n} cạnh, SPEC: 3 (2 FF đồng bộ + 1 cạnh ghi cờ)"
    assert await tb.r(DATA_IN) == 1
    await tb.w(STATUS, 1)
    await tb.cycles(1)
    tb.drive(0)
    await tb.cycles(6)
    # DATA_IN: chân đặt sau cạnh P; giao dịch đọc bắt đầu ngay có ACCESS ở cạnh P+2 (thấy giá trị cũ),
    # bắt đầu sau 1 cạnh có ACCESS ở P+3 (thấy giá trị mới: đúng 2 FF đồng bộ)
    await RisingEdge(dut.clk_i)
    tb.drive(1)
    assert await tb.r(DATA_IN) == 0, "ACCESS ở P+2: chưa qua đủ 2 FF"
    tb.drive(0)
    await tb.cycles(6)
    await RisingEdge(dut.clk_i)
    tb.drive(1)
    await RisingEdge(dut.clk_i)
    assert await tb.r(DATA_IN) == 1, "ACCESS ở P+3: phải thấy giá trị mới"
    tb.drive(0)
    await tb.cycles(6)
    for v in (IMASK, 0x5555_5555 & IMASK, 0xAAAA_AAAA & IMASK, 1 << (NUM_IN - 1), 0):
        tb.drive(v)
        await tb.cycles(4)
        assert await tb.r(DATA_IN) == v
    # đồng bộ hóa: nhiễu một cycle trên chân (không lọc) vẫn thấy được 1 cycle ở DATA_IN, không mất
    await tb.w(RISE_EN, IMASK)
    await tb.w(INTR_EN, IMASK)
    await tb.w(STATUS, M32)
    await RisingEdge(dut.clk_i)
    tb.drive(0x2)
    await RisingEdge(dut.clk_i)
    tb.drive(0)
    await tb.cycles(6)
    assert await tb.r(STATUS) == 0x2, "xung 1 cycle khi chưa bật lọc phải được ghi nhận"
    tb.finish()


# =============================================================================================== GPIO4
@cocotb.test()
async def test_edges_and_irq(dut):
    """TEST-GPIO4: sườn lên / xuống / cả hai, mặt nạ theo chân, INTR_STATUS w1c từng bit, irq_o theo INTR_EN."""
    tb = await start(dut)
    pin = lambda b: 1 << (b % NUM_IN)  # noqa: E731
    await tb.w(RISE_EN, pin(0) | pin(2))
    await tb.w(FALL_EN, pin(1) | pin(2))
    await tb.cycles(1)
    # sườn lên ở chân 0,1,2,3 -> chỉ 0 và 2 (rise-en)
    tb.drive(pin(0) | pin(1) | pin(2) | pin(3))
    await tb.cycles(6)
    assert await tb.r(STATUS) == pin(0) | pin(2)
    assert int(dut.irq_o.value) == 0, "INTR_EN = 0 nên irq_o = 0 dù có cờ"
    # sườn xuống ở chân 0,1,2,3 -> chỉ 1 và 2 (fall-en); chân 0 giữ cờ cũ
    tb.drive(0)
    await tb.cycles(6)
    assert await tb.r(STATUS) == pin(0) | pin(1) | pin(2)
    # irq_o chỉ theo cờ được bật trong INTR_EN
    await tb.w(INTR_EN, pin(3))
    await tb.cycles(1)
    assert int(dut.irq_o.value) == 0
    await tb.w(INTR_EN, pin(1))
    await tb.cycles(1)
    assert int(dut.irq_o.value) == 1
    # xóa từng bit (w1c): ghi 0 không đổi, ghi 1 bit khác không đổi, ghi đúng bit thì xóa
    await tb.w(STATUS, 0)
    assert await tb.r(STATUS) == pin(0) | pin(1) | pin(2)
    await tb.w(STATUS, pin(0))
    assert await tb.r(STATUS) == pin(1) | pin(2)
    assert int(dut.irq_o.value) == 1
    await tb.w(STATUS, pin(1))
    assert await tb.r(STATUS) == pin(2)
    await tb.cycles(1)
    assert int(dut.irq_o.value) == 0, "hết cờ được bật trong INTR_EN thì irq_o hạ"
    await tb.w(INTR_EN, M32)
    await tb.cycles(1)
    assert int(dut.irq_o.value) == 1
    await tb.w(STATUS, M32)
    await tb.cycles(1)
    assert int(dut.irq_o.value) == 0 and await tb.r(STATUS) == 0
    # nhiều chân cùng lúc, cả hai sườn
    await tb.w(RISE_EN, IMASK)
    await tb.w(FALL_EN, IMASK)
    tb.drive(IMASK)
    await tb.cycles(6)
    assert await tb.r(STATUS) == IMASK
    await tb.w(STATUS, M32)
    tb.drive(0)
    await tb.cycles(6)
    assert await tb.r(STATUS) == IMASK
    # tắt cả hai: không có cờ mới
    await tb.w(STATUS, M32)
    await tb.w(RISE_EN, 0)
    await tb.w(FALL_EN, 0)
    tb.drive(IMASK)
    await tb.cycles(6)
    tb.drive(0)
    await tb.cycles(6)
    assert await tb.r(STATUS) == 0
    tb.finish()


@cocotb.test()
async def test_irq_level_semantics(dut):
    """TEST-GPIO4: irq_o là mức: giữ cho tới khi xóa cờ; cờ mới sau khi xóa lại kéo irq_o lên."""
    tb = await start(dut)
    await tb.w(RISE_EN, 1)
    await tb.w(INTR_EN, 1)
    for _ in range(3):
        tb.drive(1)
        await tb.cycles(6)
        assert int(dut.irq_o.value) == 1
        tb.drive(0)
        await tb.cycles(6)
        assert int(dut.irq_o.value) == 1, "mức ngắt phải giữ khi chân đã về 0"
        await tb.w(STATUS, 1)
        await tb.cycles(2)
        assert int(dut.irq_o.value) == 0
    tb.finish()


# =============================================================================================== GPIO5
async def pulse_bit(tb, bit, width, level):
    """Đặt chân `bit` về `level` đúng `width` cạnh clock rồi trả lại mức cũ (các chân khác giữ nguyên)."""
    await RisingEdge(tb.dut.clk_i)
    tb.drive((tb.pins & ~(1 << bit)) | (level << bit))
    for _ in range(width):
        await RisingEdge(tb.dut.clk_i)
    tb.drive((tb.pins & ~(1 << bit)) | ((1 - level) << bit))


@cocotb.test()
async def test_filter_threshold(dut):
    """TEST-GPIO5: xung M cycle bị loại nếu M < N, được chấp nhận nếu M >= N (N = 0, 1: chấp nhận ngay)."""
    tb = await start(dut)
    bit = min(3, NUM_IN - 1)
    await tb.w(FILTER_EN, 1 << bit)
    for n in (0, 1, 2, 3, 5, 8):
        await tb.w(FILTER_CYCLES, n)
        need = max(n, 1)
        for level in (1, 0):
            # level 1: xung cao trên nền thấp (sườn lên); level 0: xung thấp trên nền cao (sườn xuống)
            tb.drive((1 << bit) if level == 0 else 0)
            await tb.w(RISE_EN, (1 << bit) if level == 1 else 0)
            await tb.w(FALL_EN, (1 << bit) if level == 0 else 0)
            await tb.cycles(need + 8)
            for width in range(1, need + 3):
                await tb.w(STATUS, M32)
                await pulse_bit(tb, bit, width, level)
                await tb.cycles(n + 10)
                got = (await tb.r(STATUS)) >> bit & 1
                assert got == int(width >= need), f"N={n} mức {level} xung {width} cycle: cờ = {got}"
            tb.drive(0)
            await tb.cycles(need + 8)
    tb.finish()


@cocotb.test()
async def test_filter_latency_and_large_n(dut):
    """TEST-GPIO5: độ trễ chân→irq của chân có lọc = 3 + max(N,1); N lớn (700) tới ngưỡng chính xác."""
    tb = await start(dut)
    await tb.w(FILTER_EN, 1)
    await tb.w(RISE_EN, 1)
    await tb.w(INTR_EN, 1)
    for n in (0, 1, 4, 9):
        await tb.w(FILTER_CYCLES, n)
        tb.drive(0)
        await tb.w(STATUS, 1)
        await tb.cycles(n + 8)
        await tb.w(STATUS, 1)
        await tb.cycles(3)
        got = await tb.irq_after_drive(1)
        assert got == 3 + max(n, 1), f"N={n}: độ trễ {got}, SPEC {3 + max(n, 1)}"
    await tb.w(FILTER_CYCLES, 700)
    for width, accepted in ((699, 0), (700, 1)):
        tb.drive(0)
        await tb.cycles(710)
        await tb.w(STATUS, 1)
        await pulse_bit(tb, 0, width, 1)
        await tb.cycles(720)
        assert (await tb.r(STATUS)) & 1 == accepted, f"N=700 xung {width}"
    tb.finish()


@cocotb.test()
async def test_filter_glitch_train(dut):
    """TEST-GPIO5: chuỗi xung ngắn cách nhau không cộng dồn (đếm lại khi giá trị trở về mức cũ)."""
    tb = await start(dut)
    bit = 1 if NUM_IN > 1 else 0
    await tb.w(FILTER_EN, 1 << bit)
    await tb.w(FILTER_CYCLES, 5)
    await tb.w(RISE_EN, 1 << bit)
    await tb.w(FALL_EN, 1 << bit)
    await tb.cycles(12)
    await tb.w(STATUS, M32)
    await RisingEdge(dut.clk_i)
    for on, off in ((3, 2), (4, 1), (4, 1), (2, 2)):
        for _ in range(6):
            tb.drive(1 << bit)
            await tb.cycles(on)
            tb.drive(0)
            await tb.cycles(off)
    await tb.cycles(20)
    assert await tb.r(STATUS) == 0, "xung ngắn hơn N không được cộng dồn"
    assert await tb.r(DATA_IN) == 0
    # ổn định đủ N cycle thì được nhận, rồi thả: sườn xuống cũng phải qua đủ N
    tb.drive(1 << bit)
    await tb.cycles(5 + 8)
    assert await tb.r(STATUS) == 1 << bit
    assert await tb.r(DATA_IN) == 1 << bit
    tb.finish()


@cocotb.test()
async def test_filter_per_bit_and_enable(dut):
    """TEST-GPIO5: bộ lọc bật theo từng chân; bật/tắt lọc giữa chừng không sinh sườn giả."""
    tb = await start(dut)
    lo = (1 << min(4, NUM_IN)) - 1                      # chân 0..3 (hoặc ít hơn) có lọc
    hi = IMASK & ~lo                                     # các chân còn lại không lọc
    await tb.w(FILTER_EN, lo)
    await tb.w(FILTER_CYCLES, 6)
    await tb.w(RISE_EN, IMASK)
    await tb.w(FALL_EN, IMASK)
    await tb.cycles(10)
    await tb.w(STATUS, M32)
    await RisingEdge(dut.clk_i)
    tb.drive(IMASK)                                      # xung 3 cycle trên mọi chân
    for _ in range(3):
        await RisingEdge(dut.clk_i)
    tb.drive(0)
    await tb.cycles(20)
    assert await tb.r(STATUS) == hi | 0, "chỉ chân không lọc nhận xung 3 cycle (rise), chân có lọc bị loại"
    # chân có lọc: giữ ≥ 6 cycle thì qua
    await tb.w(STATUS, M32)
    await tb.w(RISE_EN, lo)
    await tb.w(FALL_EN, 0)
    tb.drive(lo)
    await tb.cycles(20)
    assert await tb.r(STATUS) == lo
    # bật/tắt lọc khi chân đang ở mức cao ổn định: không có sườn giả
    await tb.w(STATUS, M32)
    await tb.w(FALL_EN, IMASK)
    tb.drive(IMASK)
    await tb.cycles(20)
    await tb.w(STATUS, M32)
    await tb.w(FILTER_EN, IMASK)
    await tb.cycles(20)
    await tb.w(FILTER_EN, 0)
    await tb.cycles(20)
    await tb.w(FILTER_EN, lo)
    await tb.cycles(20)
    assert await tb.r(STATUS) == 0, "bật/tắt lọc khi chân ổn định không được tạo sườn"
    assert await tb.r(DATA_IN) == IMASK
    tb.finish()


# =============================================================================================== GPIO6
@cocotb.test()
async def test_w1c_race(dut):
    """TEST-GPIO6: sự kiện sườn cùng cạnh với lệnh xóa w1c thì sự kiện thắng (set thắng).

    Quy ước cạnh: chân đặt ngay sau cạnh P thì cờ đặt ở cạnh P+3. Lệnh ghi bắt đầu ngay sau cạnh P+k có ACCESS
    (cạnh xóa) ở P+k+2. Trùng cạnh khi k = 1. Khi k <= 1 cờ phải còn (xóa trước hoặc cùng cạnh, sự kiện thắng);
    khi k >= 2 lệnh xóa đến sau sự kiện nên cờ bị xóa. Bit thứ hai (đã có cờ sẵn, không có sự kiện) luôn bị xóa.
    """
    tb = await start(dut)
    a, b = 0, NUM_IN - 1
    await tb.w(RISE_EN, (1 << a) | (1 << b))
    await tb.w(FALL_EN, 0)
    for prior in (0, 1):
        for k in range(0, 6):
            tb.drive(0)
            await tb.cycles(6)
            await tb.w(STATUS, M32)
            if prior:                                   # cờ của bit a đã có sẵn trước cuộc đua
                tb.drive(1 << a)
                await tb.cycles(6)
                tb.drive(0)
                await tb.cycles(6)
            tb.drive(1 << b)                            # tạo cờ của bit b (sẽ bị xóa trong cuộc đua)
            await tb.cycles(6)
            assert await tb.r(STATUS) & (1 << b)
            await RisingEdge(dut.clk_i)                 # cạnh P
            tb.drive((1 << a) | (1 << b))
            for _ in range(k):
                await RisingEdge(dut.clk_i)
            await tb.w(STATUS, M32)
            await tb.cycles(6)
            got = await tb.r(STATUS)
            exp_a = 1 if k <= 1 else 0
            assert got == exp_a << a, f"prior={prior} k={k}: STATUS = {got:#x}, mong đợi bit a = {exp_a}, bit b = 0"
    tb.finish()


# =============================================================================================== GPIO7
@cocotb.test()
async def test_random_vs_model(dut):
    """TEST-GPIO7: APB ngẫu nhiên + chân vào có nhiễu; bảng điểm so từng cạnh với mô hình."""
    tb = await start(dut)
    rng = random.Random(SEED)
    state = {"noise": 0.02, "stop": False}

    async def pins():
        # mỗi chân có kiểu nhiễu riêng: ổn định, nảy ngắn, nảy dài
        prof = [rng.choice((0.01, 0.15, 0.5)) for _ in range(NUM_IN)]
        while not state["stop"]:
            await RisingEdge(dut.clk_i)
            v = tb.pins
            for i in range(NUM_IN):
                if rng.random() < prof[i] * state["noise"] * 10:
                    v ^= 1 << i
            tb.drive(v)

    cocotb.start_soon(pins())
    regs = [RISE_EN, FALL_EN, INTR_EN, FILTER_EN, FILTER_CYCLES, STATUS, DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL]
    reads = [DATA_IN, STATUS, DATA_OUT_RB, RISE_EN, FALL_EN, INTR_EN, FILTER_EN, FILTER_CYCLES, CFG]
    for phase in range(8):
        state["noise"] = rng.choice((0.02, 0.1, 0.5, 1.0))
        await tb.w(FILTER_CYCLES, rng.choice((0, 1, 2, 3, 5, 9, 20)))
        await tb.w(FILTER_EN, rng.choice((0, M32, rng.getrandbits(32), 0x0000_FFFF)))
        await tb.w(RISE_EN, rng.choice((M32, rng.getrandbits(32))))
        await tb.w(FALL_EN, rng.choice((M32, rng.getrandbits(32))))
        await tb.w(INTR_EN, rng.choice((M32, rng.getrandbits(32), 0)))
        for _ in range(250):
            r = rng.random()
            if r < 0.03:
                bad = rng.choice((0x34, 0x38, 0x3C, 0x01, 0x12))
                if rng.random() < 0.5:
                    await tb.w(bad, rng.getrandbits(32), expect_err=True)
                else:
                    await tb.r(bad, expect_err=True)
            elif r < 0.45:
                a = rng.choice(reads)
                await tb.r(a)
            elif r < 0.9:
                a = rng.choice(regs)
                v = rng.choice((rng.getrandbits(32), M32, 0, 1 << rng.randrange(32)))
                if a == FILTER_CYCLES:
                    v = rng.choice((0, 1, 2, 3, 4, 7, 12))
                await tb.w(a, v)
            else:
                await tb.cycles(rng.randrange(1, 6))
    state["stop"] = True
    await tb.cycles(4)
    assert tb.sb.checked_reads > 300
    tb.finish()


@cocotb.test()
async def test_random_back_to_back_apb(dut):
    """TEST-GPIO7: giao dịch APB liên tiếp không chèn cycle nghỉ (SETUP→ACCESS→SETUP→ACCESS)."""
    tb = await start(dut)
    rng = random.Random(SEED + 100)
    d = dut
    seq = []
    for _ in range(200):
        a = rng.choice((DATA_OUT, OUT_SET, OUT_CLR, OUT_TGL, STATUS, RISE_EN, INTR_EN))
        seq.append((1, a, rng.getrandbits(32)))
        if rng.random() < 0.3:
            seq.append((0, rng.choice((DATA_OUT_RB, DATA_IN, STATUS)), 0))
    tb.drive(0)
    for pw, a, v in seq:
        d.apb_req_i.value = apb_pack(1, 0, pw, a, v)        # SETUP
        await RisingEdge(d.clk_i)
        d.apb_req_i.value = apb_pack(1, 1, pw, a, v)        # ACCESS
        await RisingEdge(d.clk_i)
    d.apb_req_i.value = 0
    await tb.cycles(4)
    tb.finish()


# =============================================================================================== GPIO8
# TEST-GPIO8 (cấu hình nhỏ NumOut = 8, NumIn = 5) dùng lại các test trên; xem tests.yml.
