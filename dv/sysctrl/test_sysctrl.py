"""Testbench cocotb cho sysctrl (BLK-SYSCTRL-001, D52, D69-D71) — bộ TEST-SYSCTRL1…SYSCTRL8.

Không có chuẩn chính thức cho bộ điều khiển reset (xem SPEC mục "Mô hình tham chiếu"). Kiểm chứng bằng:
  1. `Model`: mô hình Python theo cycle của TOÀN BỘ khối (bộ đếm reset, bộ đồng bộ nhả, RESET_CAUSE, SOFT_RESET,
     SCRATCH, bộ đồng bộ 2 FF, giải mã APB), viết độc lập với RTL từ SPEC. `Scoreboard` lấy mẫu các chân vào ở
     sườn xuống, so `rst_sys_no` và (ở pha access) `prdata/pslverr/pready` với mô hình MỖI cycle, rồi tiến mô hình
     một cycle theo đúng các chân vừa lấy mẫu.
  2. Các phép đo độc lập với mô hình, ghi cứng công thức của SPEC (ví dụ: sau xung nguồn 1 clock, rst_sys_no
     thấp đúng ResetCycles + 2 clock; nguồn thứ hai đến sau d clock thì kéo dài thành d + ResetCycles + 2),
     để một lỗi chung của mô hình và RTL không lọt.
Tham số cấu hình (ResetCycles, SocTarget) lấy từ biến môi trường PARAM_* do simflow xuất.

Quy ước lấy mẫu: mọi chân vào được lái ngay SAU sườn lên (cùng thời điểm bộ lái APB), nên RTL lấy mẫu ở sườn lên
kế tiếp, còn mô hình lấy mẫu ở sườn xuống giữa hai sườn lên. `rst_por_ni` (bất đồng bộ) chỉ đổi ngay sau sườn lên.
"""
import os
import random

import cocotb
from apb_master import ApbMaster
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge, Timer

N = int(os.environ.get("PARAM_ResetCycles", "16"))
TARGET = int(os.environ.get("PARAM_SocTarget", "0"))

ID, VERSION, TARGET_R, CLK_STATUS, BOOT_MODE = 0x00, 0x04, 0x08, 0x0C, 0x10
RESET_CAUSE, SOFT_RESET, SCRATCH0, SCRATCH1, CPU_CTRL = 0x14, 0x18, 0x20, 0x24, 0x28
OFFSETS = {ID, VERSION, TARGET_R, CLK_STATUS, BOOT_MODE, RESET_CAUSE, SOFT_RESET, SCRATCH0, SCRATCH1, CPU_CTRL}
C_POR, C_WDT, C_SW, C_DM = 1, 2, 4, 8
KEY = 0xA5
LOW = N + 2   # độ dài mức thấp của rst_sys_no (số cạnh xuống) sau một xung nguồn 1 clock (D69)


# ----------------------------------------------------------------------------- mô hình tham chiếu
class Model:
    """Mô hình theo cycle của sysctrl, viết từ SPEC (không đọc RTL)."""

    def __init__(self, n):
        self.n = n
        self.por_reset()

    def por_reset(self):
        self.cnt, self.s1, self.s2 = self.n, 0, 0
        self.cause, self.scr = C_POR, [0, 0]
        self.hold = 0                                  # CPU_CTRL.hold (D87), miền rst_por
        self.pll, self.boot = [0, 0], [0, 0]
        self.qe, self.key = 0, 0

    def read(self, off):
        if off == ID:
            return 0x53595343
        if off == VERSION:
            return 0x00010000
        if off == TARGET_R:
            return TARGET | (0xF << 8) | (self.n << 16)
        if off == CLK_STATUS:
            return self.pll[1]
        if off == BOOT_MODE:
            return self.boot[1]
        if off == RESET_CAUSE:
            return self.cause
        if off == SCRATCH0:
            return self.scr[0]
        if off == SCRATCH1:
            return self.scr[1]
        if off == CPU_CTRL:
            return self.hold
        return 0   # SOFT_RESET: wo, đọc ra 0

    def apb(self, i):
        """(pslverr, prdata mong đợi hoặc None, ghi hợp lệ?) của chân APB vừa lấy mẫu."""
        access = i["psel"] and i["penable"]
        off = i["paddr"] & 0xFF
        err = access and (off not in OFFSETS or (i["pwrite"] and i["pstrb"] != 0xF))
        wr = access and i["pwrite"] and not err
        rd = access and not i["pwrite"] and not err
        return access, err, (self.read(off) if rd else None), wr   # prdata chỉ có nghĩa khi đọc hợp lệ

    def step(self, i):
        if not i["por_n"]:
            self.por_reset()
            return
        sw = self.qe and self.key == KEY
        req = i["wdt"] or i["ndm"] or sw
        _, _, _, wr = self.apb(i)
        off = i["paddr"] & 0xFF
        cause = self.cause
        if wr and off == RESET_CAUSE:
            cause &= ~(i["pwdata"] & 0xF)
        cause |= (C_WDT if i["wdt"] else 0) | (C_SW if sw else 0) | (C_DM if i["ndm"] else 0)
        if wr and off == SCRATCH0:
            self.scr[0] = i["pwdata"]
        elif wr and off == SCRATCH1:
            self.scr[1] = i["pwdata"]
        elif wr and off == CPU_CTRL:
            self.hold = i["pwdata"] & 1
        self.qe = int(wr and off == SOFT_RESET)
        if self.qe:
            self.key = i["pwdata"] & 0xFF
        self.cause = cause
        self.pll = [i["pll"], self.pll[0]]
        self.boot = [i["boot"], self.boot[0]]
        if req:
            self.cnt, self.s1, self.s2 = self.n, 0, 0
        else:
            s1 = int(self.cnt == 0)
            s2 = self.s1
            self.cnt = max(self.cnt - 1, 0)
            self.s1, self.s2 = s1, s2


class Scoreboard:
    def __init__(self, dut):
        self.dut, self.m, self.errors, self.run, self.cycles = dut, Model(N), [], True, 0

    def sample(self):
        d = self.dut
        req = int(d.apb_req_i.value)
        return {"por_n": int(d.rst_por_ni.value), "wdt": int(d.wdt_rst_i.value), "ndm": int(d.ndmreset_i.value),
                "pll": int(d.pll_locked_i.value), "boot": int(d.boot_sel_i.value),
                "psel": (req >> 73) & 1, "penable": (req >> 72) & 1, "pwrite": (req >> 71) & 1,
                "paddr": (req >> 39) & 0xFFFFFFFF, "pwdata": (req >> 7) & 0xFFFFFFFF, "pstrb": (req >> 3) & 0xF}

    async def loop(self):
        while self.run:
            await FallingEdge(self.dut.clk_i)
            i = self.sample()
            if not i["por_n"]:
                self.m.por_reset()                         # reset bất đồng bộ: DUT đã về trạng thái reset
            self.cycles += 1
            if int(self.dut.rst_sys_no.value) != self.m.s2:
                self.errors.append(f"cycle {self.cycles}: rst_sys_no = {int(self.dut.rst_sys_no.value)}, mô hình {self.m.s2}")
            exp_cpu = self.m.s2 & (1 - self.m.hold)
            if int(self.dut.rst_cpu_no.value) != exp_cpu:
                self.errors.append(f"cycle {self.cycles}: rst_cpu_no = {int(self.dut.rst_cpu_no.value)}, mô hình {exp_cpu}")
            if not i["por_n"] and int(self.dut.rst_sys_no.value) != 0:
                self.errors.append(f"cycle {self.cycles}: rst_sys_no phải thấp khi rst_por_ni thấp")
            access, err, rdata, _ = self.m.apb(i)
            if access:
                rsp = int(self.dut.apb_rsp_o.value)
                if not (rsp >> 33) & 1:
                    self.errors.append(f"cycle {self.cycles}: pready thấp")
                if (rsp & 1) != int(err):
                    self.errors.append(f"cycle {self.cycles}: pslverr = {rsp & 1}, mô hình {int(err)} (addr {i['paddr']:#x})")
                if rdata is not None and ((rsp >> 1) & 0xFFFFFFFF) != rdata:
                    self.errors.append(f"cycle {self.cycles}: prdata {(rsp >> 1) & 0xFFFFFFFF:#x}, mô hình {rdata:#x}"
                                       f" (addr {i['paddr']:#x})")
            self.m.step(i)

    def start(self):
        self.task = cocotb.start_soon(self.loop())

    async def finish(self):
        self.run = False
        await FallingEdge(self.dut.clk_i)
        assert self.cycles > 0, "scoreboard không chạy"
        assert not self.errors, f"{len(self.errors)} lỗi so với mô hình, đầu tiên: {self.errors[:5]}"


# ----------------------------------------------------------------------------- tiện ích
class Tb:
    def __init__(self, dut):
        self.dut = dut
        self.apb = ApbMaster(dut)
        self.sb = Scoreboard(dut)

    async def start(self, por_cycles=3, scoreboard=True):
        d = self.dut
        d.wdt_rst_i.value, d.ndmreset_i.value, d.pll_locked_i.value, d.boot_sel_i.value = 0, 0, 0, 0
        d.rst_por_ni.value = 0
        self.apb.idle()
        cocotb.start_soon(Clock(d.clk_i, 20, unit="ns").start())
        await RisingEdge(d.clk_i)
        if scoreboard:
            self.sb.start()
        await self.por_release(por_cycles)

    async def por_release(self, hold=3):
        """Giữ por thấp `hold` sườn lên rồi nhả ngay sau một sườn lên (nhả đồng bộ, ASM-002)."""
        for _ in range(hold):
            await RisingEdge(self.dut.clk_i)
        self.dut.rst_por_ni.value = 1

    async def por_assert(self):
        await RisingEdge(self.dut.clk_i)
        self.dut.rst_por_ni.value = 0

    async def pulse(self, sig, cycles=1):
        """Giữ `sig` cao đúng `cycles` sườn lên (được RTL lấy mẫu `cycles` lần). Kết thúc ngay sau sườn lên cuối."""
        await RisingEdge(self.dut.clk_i)
        sig.value = 1
        for _ in range(cycles):
            await RisingEdge(self.dut.clk_i)
        sig.value = 0

    async def capture(self, n, out):
        """Lấy `n` mẫu rst_sys_no ở các sườn xuống kế tiếp, nối vào `out`."""
        for _ in range(n):
            await FallingEdge(self.dut.clk_i)
            out.append(int(self.dut.rst_sys_no.value))

    async def wait_released(self, limit=None):
        for _ in range(limit or (N + 20)):
            await FallingEdge(self.dut.clk_i)
            if int(self.dut.rst_sys_no.value):
                return
        raise AssertionError("rst_sys_no không nhả")

    async def idle(self, n):
        for _ in range(n):
            await RisingEdge(self.dut.clk_i)

    async def settle(self):
        """Chờ hệ thống ra khỏi reset sau por/xung nguồn."""
        await self.idle(1)
        await self.wait_released(2 * N + 20)
        await self.idle(1)

    async def cause(self):
        return await self.apb.read(RESET_CAUSE)

    async def clear_cause(self):
        await self.apb.write(RESET_CAUSE, 0xF)
        assert await self.cause() == 0

    async def finish(self):
        await self.sb.finish()


def runs(samples):
    """Danh sách độ dài các đoạn thấp liên tiếp trong chuỗi mẫu rst_sys_no."""
    out, cur = [], 0
    for s in samples:
        if s == 0:
            cur += 1
        elif cur:
            out.append(cur)
            cur = 0
    if cur:
        out.append(cur)
    return out


async def source_pulse_measure(tb, sig, cycles=1):
    """Xung nguồn `cycles` clock; trả danh sách độ dài các đoạn thấp của rst_sys_no."""
    await RisingEdge(tb.dut.clk_i)
    out = []
    cap = cocotb.start_soon(tb.capture(cycles + LOW + 6, out))
    sig.value = 1
    for _ in range(cycles):
        await RisingEdge(tb.dut.clk_i)
    sig.value = 0
    await cap
    return out


# ----------------------------------------------------------------------------- SYSCTRL1: reset value, ID, TARGET
@cocotb.test()
async def test_reset_values_and_id(dut):
    """TEST-SYSCTRL1: giá trị reset, ID/VERSION/TARGET, SOFT_RESET đọc 0, lỗi bus."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    assert await tb.apb.read(ID) == 0x53595343
    assert await tb.apb.read(VERSION) == 0x00010000
    assert await tb.apb.read(TARGET_R) == TARGET | (0xF << 8) | (N << 16)
    assert await tb.apb.read(CLK_STATUS) == 0
    assert await tb.apb.read(BOOT_MODE) == 0
    assert await tb.cause() == C_POR, "sau reset nguồn chỉ bit por"
    assert await tb.apb.read(SCRATCH0) == 0 and await tb.apb.read(SCRATCH1) == 0
    assert await tb.apb.read(SOFT_RESET) == 0
    await tb.apb.write(ID, 0xFFFFFFFF)                   # ro: ghi bị bỏ qua, không lỗi
    await tb.apb.write(VERSION, 0xFFFFFFFF)
    assert await tb.apb.read(ID) == 0x53595343 and await tb.apb.read(VERSION) == 0x00010000
    await tb.apb.read(0x1C, expect_err=True)             # lỗ trống giữa SOFT_RESET và SCRATCH0
    await tb.apb.read(0x2C, expect_err=True)                 # sau CPU_CTRL (0x28)
    await tb.apb.write(0x30, 1, expect_err=True)
    await tb.apb.write(SCRATCH0, 0x1234, strb=0x3, expect_err=True)   # ghi một phần: lỗi, không đổi
    assert await tb.apb.read(SCRATCH0) == 0
    await tb.apb.write(SOFT_RESET, KEY, strb=0x1, expect_err=True)   # ghi một phần: lỗi, KHÔNG kích reset
    await tb.idle(N + 8)
    assert int(dut.rst_sys_no.value) == 1 and await tb.cause() == C_POR
    await tb.finish()


# ----------------------------------------------------------------------------- SYSCTRL2: reset nguồn
@cocotb.test()
async def test_por_hold_and_release(dut):
    """TEST-SYSCTRL2: rst_sys_no thấp suốt khi por thấp (bất đồng bộ); sau nhả thấp đúng ResetCycles + 2 mẫu."""
    tb = Tb(dut)
    d = dut
    await tb.start(por_cycles=5)
    await tb.settle()
    for hold in (1, 4):
        await tb.por_assert()
        await Timer(1, unit="ns")
        assert int(d.rst_sys_no.value) == 0, "por thấp phải kéo rst_sys_no thấp ngay (bất đồng bộ)"
        samples = []
        cap = cocotb.start_soon(tb.capture(hold + LOW + 6, samples))
        for _ in range(hold):
            await RisingEdge(d.clk_i)
        d.rst_por_ni.value = 1                     # nhả ngay sau sườn lên thứ `hold`
        await cap
        assert samples[:hold] == [0] * hold, "por thấp: rst_sys_no thấp ở mọi mẫu"
        assert runs(samples) == [hold + LOW], f"hold={hold}: {runs(samples)} != {[hold + LOW]} ({samples})"
        await tb.settle()
    # nhiễu por ngắn không chứa sườn nào của clock: vẫn reset bất đồng bộ toàn bộ (mô hình được reset tay)
    await tb.apb.write(SCRATCH0, 0x55)
    await tb.pulse(d.wdt_rst_i)
    await tb.settle()
    assert await tb.cause() & C_WDT
    await RisingEdge(d.clk_i)
    await Timer(2, unit="ns")
    d.rst_por_ni.value = 0
    await Timer(2, unit="ns")
    assert int(d.rst_sys_no.value) == 0
    d.rst_por_ni.value = 1
    tb.sb.m.por_reset()
    await tb.settle()
    assert await tb.cause() == C_POR and await tb.apb.read(SCRATCH0) == 0
    await tb.finish()


# ----------------------------------------------------------------------------- SYSCTRL3: từng nguồn reset
async def one_source(tb, sig, expect_cause, cycles=1):
    await tb.clear_cause()
    got = await source_pulse_measure(tb, sig, cycles)
    assert runs(got) == [cycles - 1 + LOW], f"độ dài rst_sys_no {runs(got)} != {[cycles - 1 + LOW]}: {got}"
    assert got[0] == 1 and got[1] == 0, "hạ đúng một cạnh sau cạnh lấy mẫu nguồn"
    await tb.settle()
    assert await tb.cause() == expect_cause


@cocotb.test()
async def test_wdt_reset(dut):
    """TEST-SYSCTRL3a: wdt_rst_i (xung 1 và 5 clock) -> cause wdt, rst_sys_no thấp ResetCycles+2 (+ độ rộng xung - 1)."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await one_source(tb, dut.wdt_rst_i, C_WDT)
    await one_source(tb, dut.wdt_rst_i, C_WDT, cycles=5)
    await tb.finish()


@cocotb.test()
async def test_ndmreset(dut):
    """TEST-SYSCTRL3b: ndmreset_i -> cause dm, độ dài như trên."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await one_source(tb, dut.ndmreset_i, C_DM)
    await one_source(tb, dut.ndmreset_i, C_DM, cycles=3)
    await tb.finish()


@cocotb.test()
async def test_soft_reset_key(dut):
    """TEST-SYSCTRL3c, 4: SOFT_RESET khóa 0xA5 kích reset (cause sw); khóa sai bị bỏ qua, không lỗi bus."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await tb.clear_cause()
    for bad in (0x00, 0xA4, 0xA1, 0x05, 0xB5, 0xE5, 0x5A, 0xFF, 0x100, 0xFFFFFF00):
        await tb.apb.write(SOFT_RESET, bad)
        await tb.idle(3)
        assert int(dut.rst_sys_no.value) == 1, f"khóa sai {bad:#x} không được reset"
    assert await tb.cause() == 0
    # khóa đúng: đo độ dài từ cạnh ghi (qe một cycle sau cạnh access) -> rst_sys_no thấp ResetCycles + 2
    out = []
    cap = cocotb.start_soon(tb.capture(2 * N + 20, out))
    await tb.apb.write(SOFT_RESET, KEY)
    await cap
    assert runs(out) == [LOW], f"một lần ghi khóa đúng = đúng một đoạn reset dài {LOW}: {runs(out)}"
    await tb.settle()
    assert await tb.cause() == C_SW
    assert await tb.apb.read(SOFT_RESET) == 0
    # ghi khóa kèm bit cao: chỉ bit [7:0] được so
    await tb.clear_cause()
    await tb.apb.write(SOFT_RESET, 0x1A5)
    await tb.settle()
    assert await tb.cause() == C_SW
    await tb.finish()


@cocotb.test()
async def test_multi_cause(dut):
    """TEST-SYSCTRL5: nhiều nguồn cùng lúc -> nhiều bit cause, một đoạn reset; nguồn lệch pha vẫn cộng dồn cause."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await tb.clear_cause()
    await RisingEdge(dut.clk_i)
    dut.wdt_rst_i.value = 1
    dut.ndmreset_i.value = 1
    await RisingEdge(dut.clk_i)
    dut.wdt_rst_i.value = 0
    dut.ndmreset_i.value = 0
    await tb.settle()
    assert await tb.cause() == C_WDT | C_DM
    # lệch pha: wdt rồi (đang giữ reset) ndm, rồi sw
    await tb.clear_cause()
    await tb.pulse(dut.wdt_rst_i)
    await tb.idle(3)
    assert int(dut.rst_sys_no.value) == 0
    await tb.pulse(dut.ndmreset_i)
    await tb.apb.write(SOFT_RESET, KEY)            # bus vẫn dùng được khi hệ thống đang reset (miền por)
    await tb.settle()
    assert await tb.cause() == C_WDT | C_DM | C_SW
    await tb.finish()


@cocotb.test()
async def test_cause_w1c(dut):
    """TEST-SYSCTRL6: RESET_CAUSE w1c từng bit; ghi 0 không đổi; set của phần cứng thắng xóa cùng cycle; por xóa được."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    assert await tb.cause() == C_POR
    await tb.apb.write(RESET_CAUSE, 0)             # ghi 0: không xóa
    assert await tb.cause() == C_POR
    await tb.apb.write(RESET_CAUSE, C_WDT | C_SW | C_DM)   # bit chưa đặt: không đổi, por còn
    assert await tb.cause() == C_POR
    await tb.apb.write(RESET_CAUSE, C_POR)
    assert await tb.cause() == 0
    # tạo cả ba nguyên nhân rồi xóa lần lượt
    await tb.pulse(dut.wdt_rst_i)
    await tb.pulse(dut.ndmreset_i)
    await tb.apb.write(SOFT_RESET, KEY)
    await tb.settle()
    assert await tb.cause() == C_WDT | C_DM | C_SW
    for bit, left in ((C_DM, C_WDT | C_SW), (C_WDT, C_SW), (C_SW, 0)):
        await tb.apb.write(RESET_CAUSE, bit)
        assert await tb.cause() == left
    # set thắng xóa: giữ wdt_rst_i = 1 trong lúc ghi w1c
    dut.wdt_rst_i.value = 1
    await tb.apb.write(RESET_CAUSE, 0xF)
    dut.wdt_rst_i.value = 0
    await tb.settle()
    assert await tb.cause() == C_WDT
    # set thắng xóa đúng cycle: bit dm đã đặt, ghi w1c xóa dm trong cycle access trùng cycle lấy mẫu ndmreset_i
    for with_set in (True, False):
        await tb.pulse(dut.ndmreset_i)
        await tb.settle()
        assert await tb.cause() & C_DM
        await RisingEdge(dut.clk_i)
        dut.apb_req_i.value = (1 << 73) | (1 << 71) | (RESET_CAUSE << 39) | (C_DM << 7) | (0xF << 3)       # SETUP
        await RisingEdge(dut.clk_i)
        dut.apb_req_i.value = (1 << 73) | (1 << 72) | (1 << 71) | (RESET_CAUSE << 39) | (C_DM << 7) | (0xF << 3)
        dut.ndmreset_i.value = int(with_set)                                                                # ACCESS
        await RisingEdge(dut.clk_i)
        dut.ndmreset_i.value = 0
        dut.apb_req_i.value = 0
        await tb.settle()
        assert (await tb.cause() & C_DM != 0) == with_set, f"with_set={with_set}"
        await tb.clear_cause()
    await tb.finish()


@cocotb.test()
async def test_scratch_retention(dut):
    """TEST-SYSCTRL7: SCRATCH0/1 sống qua reset hệ thống (wdt, dm, sw) và mất sau reset nguồn; cause por trở lại."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await tb.apb.write(SCRATCH0, 0xDEADBEEF)
    await tb.apb.write(SCRATCH1, 0x12345678)
    await tb.clear_cause()
    await tb.pulse(dut.wdt_rst_i)
    await tb.settle()
    await tb.pulse(dut.ndmreset_i)
    await tb.settle()
    await tb.apb.write(SOFT_RESET, KEY)
    await tb.settle()
    assert await tb.apb.read(SCRATCH0) == 0xDEADBEEF and await tb.apb.read(SCRATCH1) == 0x12345678
    assert await tb.cause() == C_WDT | C_DM | C_SW
    await tb.por_assert()
    await tb.por_release(2)
    await tb.settle()
    assert await tb.apb.read(SCRATCH0) == 0 and await tb.apb.read(SCRATCH1) == 0
    assert await tb.cause() == C_POR, "reset nguồn xóa mọi nguyên nhân cũ, chỉ còn por"
    await tb.finish()


@cocotb.test()
async def test_boot_pll_sync(dut):
    """TEST-SYSCTRL8: boot_sel_i và pll_locked_i qua 2 FF: không đọc thấy trước 2 cạnh, đọc thấy đúng sau 2 cạnh."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    for sig, reg in ((dut.boot_sel_i, BOOT_MODE), (dut.pll_locked_i, CLK_STATUS)):
        for level in (1, 0):
            # Đổi chân ngay sau sườn lên e, đọc ngay: pha access của lệnh đọc rơi sau sườn e+1, khi mới có tầng 1 của
            # bộ đồng bộ đổi -> giá trị đọc còn là mức cũ. Đọc lần sau (access sau sườn e+3 trở đi) phải là mức mới.
            await RisingEdge(dut.clk_i)
            sig.value = level
            assert await tb.apb.read(reg) == 1 - level, "bộ đồng bộ 2 FF: chưa thấy mức mới sau 1 sườn"
            assert await tb.apb.read(reg) == level, "mức mới phải thấy sau 2 sườn"
            await tb.idle(2)
    # xung ngắn 1 clock: đi qua bộ đồng bộ thành đúng 1 cycle ở đầu ra (kiểm bằng scoreboard theo cycle)
    await tb.pulse(dut.boot_sel_i)
    await tb.pulse(dut.pll_locked_i, 2)
    await tb.idle(5)
    # đổi liên tục mỗi cycle: bộ đồng bộ phải trễ đúng 2 cycle (scoreboard so từng cycle)
    for _ in range(12):
        await RisingEdge(dut.clk_i)
        dut.boot_sel_i.value = random.getrandbits(1)
        dut.pll_locked_i.value = random.getrandbits(1)
        await tb.apb.read(BOOT_MODE)
        await tb.apb.read(CLK_STATUS)
    await tb.finish()


# ----------------------------------------------------------------------------- SYSCTRL9: nguồn đến lúc đang giữ reset
@cocotb.test()
async def test_source_during_reset(dut):
    """TEST-SYSCTRL9: nguồn thứ hai sau d clock (d = 1..ResetCycles+4): d <= ResetCycles+2 -> một đoạn d+ResetCycles+2;
    d lớn hơn -> hai đoạn riêng (SPEC, mục Hành vi theo cycle)."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    ds = sorted({1, 2, 3, N // 2, N - 1, N, N + 1, N + 2, N + 3, N + 4} - {0}) if N > 6 else list(range(1, N + 6))
    for sig_a, sig_b in ((dut.wdt_rst_i, dut.ndmreset_i), (dut.ndmreset_i, dut.wdt_rst_i)):
        for d in ds:
            await tb.clear_cause()
            await RisingEdge(dut.clk_i)
            out = []
            cap = cocotb.start_soon(tb.capture(d + LOW + 8, out))
            sig_a.value = 1
            await RisingEdge(dut.clk_i)          # cạnh k: nguồn A được lấy mẫu
            sig_a.value = 0
            for _ in range(d - 1):
                await RisingEdge(dut.clk_i)
            sig_b.value = 1
            await RisingEdge(dut.clk_i)          # cạnh k + d: nguồn B được lấy mẫu
            sig_b.value = 0
            await cap
            want = [d + LOW] if d <= LOW else [LOW, LOW]
            assert runs(out) == want, f"d={d}: các đoạn thấp {runs(out)} != {want}"
            await tb.settle()
            assert await tb.cause() == C_WDT | C_DM
    await tb.finish()


@cocotb.test()
async def test_source_held_and_por_in_reset(dut):
    """TEST-SYSCTRL9b: nguồn giữ mức cao giữ hệ thống trong reset; por đến lúc đang giữ reset xóa cause và scratch."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await tb.apb.write(SCRATCH0, 0xCAFE)
    await tb.clear_cause()
    held = 7
    out = []
    await RisingEdge(dut.clk_i)
    cap = cocotb.start_soon(tb.capture(held + LOW + 6, out))
    dut.wdt_rst_i.value = 1
    for _ in range(held):
        await RisingEdge(dut.clk_i)
    dut.wdt_rst_i.value = 0
    await cap
    assert runs(out) == [held - 1 + LOW], out
    await tb.settle()
    assert await tb.cause() == C_WDT and await tb.apb.read(SCRATCH0) == 0xCAFE
    # por đến lúc đang giữ reset do wdt
    await tb.pulse(dut.wdt_rst_i)
    await tb.idle(2)
    assert int(dut.rst_sys_no.value) == 0
    await tb.por_assert()
    await tb.por_release(2)
    await tb.settle()
    assert await tb.cause() == C_POR and await tb.apb.read(SCRATCH0) == 0
    await tb.finish()


@cocotb.test()
async def test_glitch_on_sources(dut):
    """TEST-SYSCTRL10: nhiễu ngắn trên wdt_rst_i / ndmreset_i. Xung nằm giữa hai sườn (không chứa sườn lên) bị bỏ qua
    hoàn toàn; xung 1 clock (chứa đúng một sườn lên) kích reset đầy đủ. Nhiễu vắt qua sườn lên là lấy mẫu hợp lệ
    (thuộc test_wdt_reset/test_ndmreset); mô hình chỉ lấy mẫu ở sườn xuống nên không dùng cho nhiễu vắt sườn."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    await tb.clear_cause()
    for sig in (dut.wdt_rst_i, dut.ndmreset_i):
        for width_ns in (1, 3, 8):
            await RisingEdge(dut.clk_i)
            await Timer(1, unit="ns")
            sig.value = 1
            await Timer(width_ns, unit="ns")
            sig.value = 0                        # kết thúc trước sườn xuống (10 ns) và sườn lên kế tiếp
            await tb.idle(2)
            assert int(dut.rst_sys_no.value) == 1, f"nhiễu {width_ns} ns không chứa sườn lên không được reset"
        assert await tb.cause() == 0
        # xung 1 clock (chứa đúng một sườn lên, lái đúng quy ước) kích reset đầy đủ
        await tb.pulse(sig)
        await tb.settle()
        assert await tb.cause() == (C_WDT if sig is dut.wdt_rst_i else C_DM)
        await tb.clear_cause()
    await tb.finish()


# ----------------------------------------------------------------------------- SYSCTRL11: ngẫu nhiên so với mô hình
@cocotb.test()
async def test_random_vs_model(dut):
    """TEST-SYSCTRL11: kích thích ngẫu nhiên (truy cập APB hợp lệ/lỗi, khóa reset mềm, nguồn, nhiễu por, chân ngoài)
    so với mô hình theo từng cycle."""
    tb = Tb(dut)
    await tb.start()
    rng = random.Random(0x5C7)
    stop = [False]

    async def sources():
        while not stop[0]:
            await RisingEdge(dut.clk_i)
            r = rng.random()
            dut.wdt_rst_i.value = int(r < 0.01 * (1 + (N < 4) * 4))
            dut.ndmreset_i.value = int(0.01 <= r < 0.02)
            if rng.random() < 0.05:
                dut.boot_sel_i.value = rng.getrandbits(1)
            if rng.random() < 0.05:
                dut.pll_locked_i.value = rng.getrandbits(1)
            if rng.random() < 0.004:                      # por ngắn (1-3 cycle)
                dut.rst_por_ni.value = 0
                for _ in range(rng.randint(1, 3)):
                    await RisingEdge(dut.clk_i)
                dut.rst_por_ni.value = 1

    cocotb.start_soon(sources())
    offs = sorted(OFFSETS) + [0x1C, 0x2C, 0x30, 0xFC]
    for _ in range(500 if N < 100 else 150):
        off = rng.choice(offs)
        strb = 0xF if rng.random() < 0.85 else rng.choice([0, 1, 3, 7, 0xE])
        if off == SOFT_RESET and rng.random() < 0.6:
            data = rng.choice([KEY, KEY, rng.getrandbits(8), 0x1A5])
        else:
            data = rng.getrandbits(32)
        if rng.random() < 0.5:
            rsp_err = off not in OFFSETS or strb != 0xF
            await tb.apb.write(off, data, strb=strb, expect_err=rsp_err)
        else:
            await tb.apb.read(off, expect_err=off not in OFFSETS)
        if rng.random() < 0.3:
            await tb.idle(rng.randint(1, 2 * N + 4))
    stop[0] = True
    await RisingEdge(dut.clk_i)
    dut.wdt_rst_i.value = 0
    dut.ndmreset_i.value = 0
    dut.rst_por_ni.value = 1
    await tb.idle(2 * N + 8)
    await tb.finish()


# ============================================================================= TEST-SYSCTRL12: giữ CPU ở reset (D87)
@cocotb.test()
async def test_cpu_hold(dut):
    """SYSCTRL12: CPU_CTRL.hold giữ rst_cpu_no thấp dù reset hệ thống đã nhả; sống qua reset hệ thống; xóa bằng reset nguồn."""
    tb = Tb(dut)
    await tb.start()
    await tb.settle()
    assert await tb.apb.read(CPU_CTRL) == 0
    assert int(dut.rst_cpu_no.value) == 1
    await tb.apb.write(CPU_CTRL, 1)
    await tb.idle(2)
    await Timer(1, unit="ns")
    assert int(dut.rst_cpu_no.value) == 0 and int(dut.rst_sys_no.value) == 1, "hold hạ rst_cpu_no, không đụng rst_sys_no"
    await tb.apb.write(SOFT_RESET, KEY)                 # reset hệ thống: CPU vẫn giữ sau khi nhả
    await tb.settle()
    await Timer(1, unit="ns")
    assert int(dut.rst_sys_no.value) == 1 and int(dut.rst_cpu_no.value) == 0
    assert await tb.apb.read(CPU_CTRL) == 1, "hold phải sống qua reset hệ thống"
    await tb.apb.write(CPU_CTRL, 0)                     # nhả CPU
    await tb.idle(2)
    await Timer(1, unit="ns")
    assert int(dut.rst_cpu_no.value) == 1
    await tb.apb.write(CPU_CTRL, 1)
    await tb.por_assert()                               # reset nguồn xóa hold
    await tb.por_release(2)
    await tb.settle()
    assert await tb.apb.read(CPU_CTRL) == 0 and int(dut.rst_cpu_no.value) == 1
    await tb.finish()
