"""Testbench cocotb cho timer (BLK-TIMER-001, D51, D66-D68) — nhóm TEST-TIMER1…TIMER9.

Không có chuẩn chính thức cho timer/watchdog. Kiểm chứng bằng mô hình Python viết độc lập với RTL,
chạy đồng bộ từng cycle (lockstep): ở mỗi sườn xuống của clk_i, monitor lấy mẫu bus APB và wdt_pause_i,
so irq_o, wdt_rst_o và dữ liệu đọc (prdata, pslverr) với mô hình, rồi cho mô hình bước qua sườn lên kế tiếp.
Vì vậy mọi lần đọc COUNT đều được kiểm chính xác tới từng cycle. Bên cạnh đó các test có định hướng
kiểm thời điểm tuyệt đối (ví dụ ngắt phải lên đúng N cycle sau lệnh ghi) để mô hình và RTL không thể
cùng sai một cách im lặng.

Quy ước thời điểm (mẫu k = sườn xuống thứ k, giữa sườn lên R(k-1) và R(k)):
  - lệnh ghi APB ở pha access tại mẫu n có hiệu lực sau R(n);
  - tick đầu tiên dùng giá trị mới là R(n+1).
"""
import os
import random

import cocotb
from apb_master import ApbMaster
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

# ----------------------------------------------------------------------------- offset thanh ghi
PRESCALE, INTR_STATE, INTR_ENABLE = 0x00, 0x04, 0x08
T_CTRL = (0x10, 0x20)
T_CMP = (0x14, 0x24)
T_COUNT = (0x18, 0x28)
WDT_CTRL, WDT_BARK, WDT_BITE, WDT_COUNT, WDT_PET, WDT_BADPET = 0x30, 0x34, 0x38, 0x3C, 0x40, 0x44
MAGIC = 0x5045_5421
REG_ADDRS = [PRESCALE, INTR_STATE, INTR_ENABLE, *T_CTRL, *T_CMP, *T_COUNT, WDT_CTRL, WDT_BARK, WDT_BITE,
             WDT_COUNT, WDT_PET, WDT_BADPET]
M32 = 0xFFFF_FFFF
I_T0, I_T1, I_BARK, I_BADPET = 1, 2, 4, 8


# ----------------------------------------------------------------------------- mô hình tham chiếu
class TimerModel:
    """Mô hình theo cycle của hợp đồng trong SPEC (mục Hành vi chức năng chi tiết)."""

    def __init__(self):
        self.reset()

    def reset(self):
        self.pre = 0
        self.prescale = 0
        self.intr = 0
        self.ie = 0
        self.t = [dict(en=0, per=0, cmp=M32, cnt=0, done=0) for _ in range(2)]
        self.mode64 = 0   # TIMER0_CTRL.mode64 (D91)
        self.c64 = 0      # bộ đếm tự do 64 bit
        self.w = dict(en=0, lock=0, bark=0x7FFFFFFF, bite=M32, cnt=0, seen=0, rst=0, lockq=0, enlat=0, bad=0)
        self.pet = None  # giá trị ghi WDT_PET đang chờ áp dụng ở sườn lên kế tiếp (xung qe)

    # ---- trạng thái dẫn xuất
    def active(self):
        w = self.w
        return w["enlat"] if w["lockq"] else w["en"]

    def cfg_ok(self):
        return self.w["bark"] != 0 and self.w["bark"] < self.w["bite"]

    @property
    def irq(self):
        return int((self.intr & self.ie) != 0)

    @property
    def irq_timer(self):
        """Ngắt thời gian mức (D91): en, chế độ 64 bit và COUNT64 >= CMP64."""
        cmp64 = (self.t[1]["cmp"] << 32) | self.t[0]["cmp"]
        return int(bool(self.t[0]["en"]) and bool(self.mode64) and self.c64 >= cmp64)

    @property
    def wdt_rst(self):
        return self.w["rst"]

    # ---- đọc: trả None nếu địa chỉ không có thanh ghi
    def read(self, addr):
        w = self.w
        if addr == PRESCALE:
            return self.prescale
        if addr == INTR_STATE:
            return self.intr
        if addr == INTR_ENABLE:
            return self.ie
        for i in range(2):
            t = self.t[i]
            if addr == T_CTRL[i]:
                return t["en"] | (t["per"] << 1) | ((self.mode64 << 2) if i == 0 else 0) | (t["done"] << 8)
            if addr == T_CMP[i]:
                return t["cmp"]
            if addr == T_COUNT[i]:
                if self.mode64:
                    return (self.c64 >> (32 * i)) & M32
                return t["cnt"]
        if addr == WDT_CTRL:
            return (w["en"] | (w["lock"] << 1) | (int(bool(self.active())) << 8) | (w["lockq"] << 9)
                    | (int(not self.cfg_ok()) << 10))
        if addr == WDT_BARK:
            return w["bark"]
        if addr == WDT_BITE:
            return w["bite"]
        if addr == WDT_COUNT:
            return w["cnt"]
        if addr == WDT_PET:
            return 0
        if addr == WDT_BADPET:
            return w["bad"]
        return None

    # ---- một sườn lên; wr = (addr, data) hoặc None
    def step(self, wr, pause):
        w = self.w
        tick = self.pre >= self.prescale
        pre_n = 0 if tick else self.pre + 1
        set_bits = 0

        # timer
        new_t = []
        for i in range(2):
            t = dict(self.t[i])
            if not t["en"] or self.mode64:     # chế độ 64 bit: hai kênh 32 bit bị vô hiệu
                t["cnt"], t["done"] = 0, 0
            elif tick and not t["done"]:
                nxt = (t["cnt"] + 1) & M32
                reached = nxt >= t["cmp"]
                if reached:
                    set_bits |= 1 << i
                if reached and t["per"]:
                    t["cnt"] = 0
                else:
                    t["cnt"] = nxt
                    if reached:
                        t["done"] = 1
            new_t.append(t)

        # bộ đếm 64 bit
        new_c64 = self.c64
        if not (self.t[0]["en"] and self.mode64):
            new_c64 = 0
        elif tick:
            new_c64 = (self.c64 + 1) & ((1 << 64) - 1)

        # watchdog
        nw = dict(w)
        act = self.active()
        pet_good = self.pet is not None and self.pet == MAGIC
        pet_bad = self.pet is not None and self.pet != MAGIC
        if pet_bad:
            set_bits |= I_BADPET
            nw["bad"] = min(255, w["bad"] + 1)
        run = tick and self.cfg_ok() and not pause and not w["rst"]
        if not act:
            nw["cnt"], nw["seen"] = 0, 0
        elif pet_good and not w["rst"]:
            nw["cnt"], nw["seen"] = 0, 0
        elif run:
            nxt = (w["cnt"] + 1) & M32
            nw["cnt"] = nxt
            if nxt >= w["bark"] and not w["seen"]:
                nw["seen"] = 1
                set_bits |= I_BARK
            if nxt >= w["bite"]:
                nw["rst"] = 1
        if w["lock"] and act:
            nw["lockq"] = 1
        nw["enlat"] = int(bool(act))

        # ghi APB (có hiệu lực sau sườn này)
        intr_clr = 0
        next_pet = None
        if wr is not None:
            addr, d = wr
            if addr == PRESCALE:
                self.prescale = d & 0xFFFF
            elif addr == INTR_STATE:
                intr_clr = d & 0xF
            elif addr == INTR_ENABLE:
                self.ie = d & 0xF
            elif addr == WDT_CTRL:
                nw["en"], nw["lock"] = d & 1, (d >> 1) & 1
            elif addr == WDT_BARK:
                nw["bark"] = d
            elif addr == WDT_BITE:
                nw["bite"] = d
            elif addr == WDT_PET:
                next_pet = d
            else:
                for i in range(2):
                    if addr == T_CTRL[i]:
                        new_t[i]["en"], new_t[i]["per"] = d & 1, (d >> 1) & 1
                        if i == 0:
                            self.mode64 = (d >> 2) & 1
                    elif addr == T_CMP[i]:
                        new_t[i]["cmp"] = d
        self.intr = (self.intr & ~intr_clr & 0xF) | set_bits
        self.pre = pre_n
        self.c64 = new_c64
        self.t = new_t
        self.w = nw
        self.pet = next_pet


# ----------------------------------------------------------------------------- bàn thử
class TimerTb:
    def __init__(self, dut):
        self.dut = dut
        self.apb = ApbMaster(dut)
        self.model = TimerModel()
        self.sample = 0
        self.irq_rise = []      # mẫu thấy irq_o lên 1
        self.rst_rise = []      # mẫu thấy wdt_rst_o lên 1
        self.writes = []        # (mẫu, addr, data) các lệnh ghi hợp lệ ở pha access
        self.intr_cnt = 0       # số lần so sánh đã thực hiện (tránh monitor "rỗng")
        cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())
        self._mon = cocotb.start_soon(self._monitor())

    async def reset(self, pause=0):
        d = self.dut
        self.apb.idle()
        d.wdt_pause_i.value = pause
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")

    async def _monitor(self):
        d, m = self.dut, self.model
        last_irq = last_rst = 0
        while True:
            await FallingEdge(d.clk_i)
            self.sample += 1
            if int(d.rst_ni.value) == 0:
                m.reset()
                last_irq = last_rst = 0
                continue
            req = int(d.apb_req_i.value)
            rsp = int(d.apb_rsp_o.value)
            psel, pen, pwr = (req >> 73) & 1, (req >> 72) & 1, (req >> 71) & 1
            addr, data, strb = (req >> 39) & M32, (req >> 7) & M32, (req >> 3) & 0xF
            pready, prdata, pslverr = (rsp >> 33) & 1, (rsp >> 1) & M32, rsp & 1
            irq, rst = int(d.irq_o.value), int(d.wdt_rst_o.value)
            it = int(d.irq_timer_o.value)
            assert it == m.irq_timer, f"mẫu {self.sample}: irq_timer_o = {it}, mô hình = {m.irq_timer} (c64={m.c64:#x})"
            assert irq == m.irq, f"mẫu {self.sample}: irq_o = {irq}, mô hình = {m.irq} (INTR={m.intr:#x} IE={m.ie:#x})"
            assert rst == m.wdt_rst, f"mẫu {self.sample}: wdt_rst_o = {rst}, mô hình = {m.wdt_rst}"
            if irq and not last_irq:
                self.irq_rise.append(self.sample)
            if rst and not last_rst:
                self.rst_rise.append(self.sample)
            last_irq, last_rst = irq, rst
            wr = None
            if psel and pen and pready:
                valid = addr in REG_ADDRS
                if pwr:
                    ok = valid and strb == 0xF
                    assert pslverr == (0 if ok else 1), f"mẫu {self.sample}: pslverr ghi {addr:#x} = {pslverr}"
                    if ok:
                        wr = (addr, data)
                        self.writes.append((self.sample, addr, data))
                else:
                    exp = m.read(addr)
                    if exp is None:
                        assert pslverr == 1 and prdata == 0, f"mẫu {self.sample}: đọc {addr:#x} phải lỗi"
                    else:
                        assert pslverr == 0, f"mẫu {self.sample}: pslverr đọc {addr:#x}"
                        assert prdata == exp, (f"mẫu {self.sample}: đọc {addr:#x} = {prdata:#x}, "
                                               f"mô hình = {exp:#x}")
                self.intr_cnt += 1
            m.step(wr, int(d.wdt_pause_i.value))

    async def cycles(self, n):
        await ClockCycles(self.dut.clk_i, n)
        await Timer(1, unit="ns")                   # chờ NBA ổn định trước khi đọc tín hiệu DUT

    async def until(self, cond, limit):
        """Chờ tới khi cond() đúng (kiểm sau mỗi cycle), tối đa limit cycle."""
        for _ in range(limit):
            if cond():
                await Timer(1, unit="ns")
                return
            await RisingEdge(self.dut.clk_i)
        raise AssertionError("hết thời gian chờ")

    async def w(self, addr, data, **kw):
        await self.apb.write(addr, data, **kw)
        await Timer(1, unit="ns")

    async def r(self, addr, **kw):
        v = await self.apb.read(addr, **kw)
        await Timer(1, unit="ns")
        return v

    def last_write(self, addr):
        return [s for (s, a, _) in self.writes if a == addr][-1]


async def mk(dut, pause=0):
    tb = TimerTb(dut)
    await tb.reset(pause)
    return tb


# ============================================================================= TEST-TIMER1: thanh ghi, reset
@cocotb.test()
async def test_reset_and_regs(dut):
    """REQ-RST-001, REQ-REG-001..003: giá trị reset, rw đọc lại, ro bỏ qua ghi, địa chỉ/strobe sai."""
    tb = await mk(dut)
    exp = {PRESCALE: 0, INTR_STATE: 0, INTR_ENABLE: 0, T_CTRL[0]: 0, T_CTRL[1]: 0, T_CMP[0]: M32, T_CMP[1]: M32,
           T_COUNT[0]: 0, T_COUNT[1]: 0, WDT_CTRL: 0,
           WDT_BARK: 0x7FFFFFFF, WDT_BITE: M32, WDT_COUNT: 0, WDT_PET: 0, WDT_BADPET: 0}
    for a, v in exp.items():
        assert await tb.r(a) == v, f"reset {a:#x}"
    assert dut.irq_o.value == 0 and dut.wdt_rst_o.value == 0
    # rw đọc lại
    await tb.w(PRESCALE, 0x1FFFF)
    assert await tb.r(PRESCALE) == 0xFFFF                       # chỉ 16 bit
    await tb.w(INTR_ENABLE, 0xFF)
    assert await tb.r(INTR_ENABLE) == 0xF
    for i in range(2):
        await tb.w(T_CMP[i], 0xDEAD_BEEF + i)
        assert await tb.r(T_CMP[i]) == 0xDEAD_BEEF + i
        await tb.w(T_CTRL[i], 0x3)
        assert await tb.r(T_CTRL[i]) & 0x103 == 0x3
        await tb.w(T_CTRL[i], 0)
    await tb.w(WDT_BARK, 0x1234)
    await tb.w(WDT_BITE, 0x5678)
    assert await tb.r(WDT_BARK) == 0x1234 and await tb.r(WDT_BITE) == 0x5678
    # ro: ghi bị bỏ qua, không lỗi
    for a in (T_COUNT[0], T_COUNT[1], WDT_COUNT, WDT_BADPET):
        await tb.w(a, 0xFFFF_FFFF)
        assert await tb.r(a) == 0
    await tb.w(T_CTRL[0], 0x1FF)                                 # bit 8 (done) là ro
    assert await tb.r(T_CTRL[0]) & 0x100 == 0
    await tb.w(T_CTRL[0], 0)
    # địa chỉ không có thanh ghi, không thẳng hàng, strobe một phần
    await tb.w(0x48, 1, expect_err=True)
    await tb.r(0x7C, expect_err=True)
    await tb.r(PRESCALE + 1, expect_err=True)
    await tb.w(PRESCALE, 0x77, strb=0x3, expect_err=True)
    assert await tb.r(PRESCALE) == 0xFFFF                       # ghi lỗi không đổi gì
    # reset giữa chừng khôi phục giá trị reset
    await tb.w(INTR_ENABLE, 0xF)
    await tb.w(WDT_BITE, 7)
    await tb.reset()
    assert await tb.r(INTR_ENABLE) == 0 and await tb.r(WDT_BITE) == M32 and await tb.r(PRESCALE) == 0


# ============================================================================= TEST-TIMER2: PRESCALE
async def irq_time(dut, presc, cmp):
    """Số mẫu từ lệnh ghi en tới lúc irq_o lên, với one-shot CMP = cmp (chuỗi ghi giống hệt nhau mỗi lần)."""
    tb = await mk(dut)
    await tb.w(PRESCALE, presc)
    await tb.w(INTR_ENABLE, I_T0)
    await tb.w(T_CMP[0], cmp)
    await tb.w(T_CTRL[0], 1)
    n = tb.last_write(T_CTRL[0])
    await tb.until(lambda: tb.irq_rise, (cmp + 2) * (presc + 1) + 10)
    return tb.irq_rise[0] - n


@cocotb.test()
async def test_prescale(dut):
    """REQ-FUNC-001: một tick mỗi PRESCALE+1 clock (0, 1, 3, 300 > 8 bit); đổi PRESCALE xuống có hiệu lực ngay."""
    for presc in (0, 1, 3, 300):
        t2 = await irq_time(dut, presc, 2)
        t6 = await irq_time(dut, presc, 6)
        assert t6 - t2 == 4 * (presc + 1), f"presc {presc}: 4 tick mất {t6 - t2} cycle"
        dut._log.info(f"PRESCALE={presc}: 4 tick = {t6 - t2} cycle")
    # đổi xuống: mô hình lockstep kiểm, thêm kiểm tuyệt đối rằng tick tới trong <= 2 cycle sau khi hạ
    tb = await mk(dut)
    await tb.w(PRESCALE, 1000)
    await tb.w(T_CMP[0], 1_000_000)
    await tb.w(T_CTRL[0], 1)
    await tb.cycles(50)
    assert await tb.r(T_COUNT[0]) == 0
    await tb.w(PRESCALE, 2)
    await tb.cycles(8)
    assert await tb.r(T_COUNT[0]) >= 2
    # PRESCALE lớn nhất: 0xFFFF -> đúng một tick sau 65536 cycle (kiểm bằng lockstep + tuyệt đối)
    tb = await mk(dut)
    await tb.w(PRESCALE, 0xFFFF)
    await tb.w(T_CMP[0], 1_000_000)
    await tb.w(T_CTRL[0], 1)
    await tb.cycles(65536 + 20)
    assert await tb.r(T_COUNT[0]) in (1, 2)
    await tb.cycles(30)


# ============================================================================= TEST-TIMER3: one-shot, chu kỳ
@cocotb.test()
async def test_oneshot(dut):
    """REQ-FUNC-002: one-shot chạm CMP đúng sau CMP tick, dừng, done = 1, en = 0 để chạy lại; CMP = 0 và 1."""
    for presc in (0, 2):
        for cmp in (5, 1, 0):
            tb = await mk(dut)
            await tb.w(PRESCALE, presc)
            await tb.w(INTR_ENABLE, I_T0)
            await tb.w(T_CMP[0], cmp)
            await tb.w(T_CTRL[0], 1)
            n = tb.last_write(T_CTRL[0])
            await tb.until(lambda: tb.irq_rise, 200)
            await tb.cycles(2)
            ticks = max(cmp, 1)
            if presc == 0:
                assert tb.irq_rise[0] - n == ticks + 1, f"cmp {cmp}: irq sau {tb.irq_rise[0] - n} mẫu"
            else:
                assert tb.irq_rise[0] - n <= ticks * (presc + 1) + 2
            await tb.cycles(30)
            ctrl = await tb.r(T_CTRL[0])
            assert ctrl & 0x100, "done"
            cnt = await tb.r(T_COUNT[0])
            assert cnt == ticks, f"COUNT sau one-shot = {cnt}"                 # CMP = 0 như 1
            assert await tb.r(INTR_STATE) == I_T0
            await tb.cycles(30)
            assert await tb.r(T_COUNT[0]) == cnt                                # đã dừng
            await tb.w(INTR_STATE, I_T0)
            assert dut.irq_o.value == 0
            await tb.cycles(40)
            assert await tb.r(INTR_STATE) == 0                                  # không bắn lại
            # chạy lại: en = 0 rồi en = 1
            await tb.w(T_CTRL[0], 0)
            ctrl = await tb.r(T_CTRL[0])
            assert ctrl & 0x100 == 0 and await tb.r(T_COUNT[0]) == 0
            await tb.w(T_CTRL[0], 1)
            await tb.cycles(60)
            assert await tb.r(INTR_STATE) == I_T0


@cocotb.test()
async def test_periodic(dut):
    """REQ-FUNC-003: periodic bắn mỗi CMP tick (CMP = 0 như 1: mỗi tick), COUNT về 0 sau mỗi lần; hai timer độc lập."""
    tb = await mk(dut)
    await tb.w(INTR_ENABLE, I_T0 | I_T1)
    await tb.w(T_CMP[0], 4)
    await tb.w(T_CMP[1], 7)
    await tb.w(T_CTRL[0], 3)
    await tb.w(T_CTRL[1], 3)
    hits = {0: [], 1: []}
    for _ in range(80):
        await RisingEdge(dut.clk_i)
        s = await tb.r(INTR_STATE)
        for i in range(2):
            if s & (1 << i):
                hits[i].append(tb.sample)
        await tb.w(INTR_STATE, s)
    assert hits[0] and hits[1]
    # chu kỳ tuyệt đối: dùng ngắt cờ + CMP = 1, mỗi tick
    tb = await mk(dut)
    await tb.w(T_CMP[0], 0)
    await tb.w(T_CTRL[0], 3)
    await tb.cycles(10)
    assert await tb.r(INTR_STATE) == I_T0
    assert await tb.r(T_COUNT[0]) == 0
    # đổi periodic -> one-shot khi đang chạy: lần chạm kế tiếp thì dừng
    tb = await mk(dut)
    await tb.w(T_CMP[0], 6)
    await tb.w(T_CTRL[0], 3)
    await tb.cycles(3)
    await tb.w(T_CTRL[0], 1)
    await tb.cycles(40)
    assert await tb.r(T_CTRL[0]) & 0x100
    # tắt rồi bật lại giữa chừng: COUNT về 0
    await tb.w(T_CTRL[0], 0)
    assert await tb.r(T_COUNT[0]) == 0


@cocotb.test()
async def test_cmp_corner(dut):
    """REQ-FUNC-004: CMP lớn (17 bit trở lên) không bắn sớm, bắn đúng ở 65541; hạ CMP dưới COUNT bắn ở tick kế."""
    tb = await mk(dut)
    await tb.w(INTR_ENABLE, I_T0)
    await tb.w(T_CMP[0], 0x1_0005)
    await tb.w(T_CTRL[0], 1)
    n = tb.last_write(T_CTRL[0])
    await tb.cycles(3000)
    assert dut.irq_o.value == 0
    await tb.until(lambda: tb.irq_rise, 70000)
    assert tb.irq_rise[0] - n == 0x1_0005 + 1
    # CMP = 0xFFFFFFFF (mặc định) không bắn trong thời gian ngắn, COUNT chạy
    tb = await mk(dut)
    await tb.w(T_CTRL[1], 1)
    await tb.cycles(100)
    assert await tb.r(T_COUNT[1]) >= 98 and await tb.r(INTR_STATE) == 0
    # hạ CMP xuống dưới COUNT khi đang chạy
    await tb.w(INTR_ENABLE, I_T1)
    await tb.w(T_CMP[1], 10)
    await tb.cycles(10)
    assert await tb.r(INTR_STATE) == I_T1
    assert dut.irq_o.value == 1


# ============================================================================= TEST-TIMER4: ngắt
@cocotb.test()
async def test_irq(dut):
    """REQ-IRQ-001..003: w1c từng bit, mặt nạ, irq_o gộp, set thắng clear cùng cycle."""
    tb = await mk(dut)
    await tb.w(T_CMP[0], 2)
    await tb.w(T_CMP[1], 3)
    await tb.w(T_CTRL[0], 1)
    await tb.w(T_CTRL[1], 1)
    await tb.cycles(30)
    assert await tb.r(INTR_STATE) == I_T0 | I_T1
    assert dut.irq_o.value == 0                                  # chưa bật mặt nạ
    await tb.w(INTR_ENABLE, I_T1)
    assert dut.irq_o.value == 1
    await tb.w(INTR_ENABLE, I_T0)
    assert dut.irq_o.value == 1
    await tb.w(INTR_STATE, I_T0)                                 # chỉ xóa bit 0
    assert await tb.r(INTR_STATE) == I_T1
    assert dut.irq_o.value == 0
    await tb.w(INTR_ENABLE, I_T0 | I_T1)
    assert dut.irq_o.value == 1
    await tb.w(INTR_STATE, 0)                                    # ghi 0 không xóa
    assert await tb.r(INTR_STATE) == I_T1
    await tb.w(INTR_STATE, I_T1)
    assert dut.irq_o.value == 0
    # set thắng clear cùng cycle: periodic CMP = 1, PRESCALE = 0 bắn mỗi cycle
    await tb.w(T_CTRL[0], 0)
    await tb.w(T_CTRL[1], 0)
    await tb.w(T_CMP[0], 1)
    await tb.w(T_CTRL[0], 3)
    for _ in range(5):
        await tb.w(INTR_STATE, I_T0)
        assert await tb.r(INTR_STATE) & I_T0 == I_T0


# ============================================================================= TEST-TIMER5: watchdog bark/bite
async def wdt_setup(tb, bark, bite, presc=0, ie=I_BARK | I_BADPET):
    await tb.w(PRESCALE, presc)
    await tb.w(WDT_BARK, bark)
    await tb.w(WDT_BITE, bite)
    await tb.w(INTR_ENABLE, ie)
    await tb.w(WDT_CTRL, 1)
    return tb.last_write(WDT_CTRL)


@cocotb.test()
async def test_wdt_bark_bite(dut):
    """REQ-WDT-001..003: bark đúng sau BARK tick, bite đúng sau BITE tick, wdt_rst_o là mức giữ tới reset."""
    for presc in (0, 3):
        tb = await mk(dut)
        n = await wdt_setup(tb, 10, 25, presc)
        await tb.until(lambda: tb.irq_rise, 500)
        assert dut.wdt_rst_o.value == 0
        if presc == 0:
            assert tb.irq_rise[0] - n == 10 + 1, f"bark sau {tb.irq_rise[0] - n}"
        assert await tb.r(INTR_STATE) == I_BARK
        await tb.until(lambda: tb.rst_rise, 500)
        if presc == 0:
            assert tb.rst_rise[0] - n == 25 + 1, f"bite sau {tb.rst_rise[0] - n}"
        await tb.cycles(100)
        assert dut.wdt_rst_o.value == 1                          # giữ mức
        assert await tb.r(WDT_COUNT) == 25                       # bộ đếm đứng sau bite
        await tb.w(INTR_STATE, I_BARK)
        await tb.w(WDT_CTRL, 0)                                  # tắt (chưa khóa)
        assert dut.wdt_rst_o.value == 1                          # bite chỉ xóa bằng reset
        assert await tb.r(WDT_COUNT) == 0
        await tb.reset()
        assert dut.wdt_rst_o.value == 0
    # bark một lần cho mỗi chu kỳ pet: xóa cờ khi đang đếm không bắn lại, pet cho phép bark lần nữa
    tb = await mk(dut)
    await wdt_setup(tb, 6, 100)
    await tb.cycles(20)
    assert await tb.r(INTR_STATE) == I_BARK
    await tb.w(INTR_STATE, I_BARK)
    await tb.cycles(30)
    assert await tb.r(INTR_STATE) == 0
    await tb.w(WDT_PET, MAGIC)
    await tb.cycles(20)
    assert await tb.r(INTR_STATE) == I_BARK


@cocotb.test()
async def test_wdt_cfg(dut):
    """REQ-WDT-004, REQ-WDT-005: BARK = 0, BARK >= BITE không chạy và báo cfg_err; en bật lại bắt đầu từ 0."""
    tb = await mk(dut)
    for bark, bite in ((0, 50), (30, 30), (40, 30)):
        await tb.w(WDT_BARK, bark)
        await tb.w(WDT_BITE, bite)
        await tb.w(WDT_CTRL, 1)
        v = await tb.r(WDT_CTRL)
        assert v & 0x700 == 0x500, f"bark {bark} bite {bite}: WDT_CTRL = {v:#x}"      # active, cfg_err
        await tb.cycles(80)
        assert await tb.r(WDT_COUNT) == 0 and dut.wdt_rst_o.value == 0
        await tb.w(WDT_CTRL, 0)
    # BARK = 1, BITE = 2 là cấu hình nhỏ nhất hợp lệ
    await tb.w(WDT_BARK, 1)
    await tb.w(WDT_BITE, 2)
    assert await tb.r(WDT_CTRL) & 0x400 == 0
    await tb.w(WDT_CTRL, 1)
    await tb.cycles(10)
    assert dut.wdt_rst_o.value == 1
    await tb.reset()
    # cấu hình trở nên không hợp lệ khi đang chạy: dừng giữ COUNT; hợp lệ lại thì chạy tiếp
    await tb.w(WDT_BARK, 100)
    await tb.w(WDT_BITE, 200)
    await tb.w(WDT_CTRL, 1)
    await tb.cycles(20)
    await tb.w(WDT_BARK, 0)
    c = await tb.r(WDT_COUNT)
    await tb.cycles(20)
    assert await tb.r(WDT_COUNT) == c
    await tb.w(WDT_BARK, 100)
    await tb.cycles(20)
    assert await tb.r(WDT_COUNT) > c
    # tắt rồi bật lại: đếm từ 0 và cờ bark cũ vẫn dính tới khi w1c
    await tb.w(WDT_CTRL, 0)
    assert await tb.r(WDT_COUNT) == 0
    await tb.w(WDT_CTRL, 1)
    await tb.cycles(5)
    assert 0 < await tb.r(WDT_COUNT) < 20


# ============================================================================= TEST-TIMER6: pet
@cocotb.test()
async def test_wdt_pet(dut):
    """REQ-WDT-006, REQ-WDT-007: pet đúng nạp lại, sai magic chỉ đếm và báo; badpet bão hòa 255."""
    tb = await mk(dut)
    await wdt_setup(tb, 30, 60)
    for _ in range(10):                                          # pet đều: không bao giờ bark/bite
        await tb.cycles(20)
        await tb.w(WDT_PET, MAGIC)
    assert dut.wdt_rst_o.value == 0 and await tb.r(INTR_STATE) == 0
    await tb.w(WDT_PET, MAGIC ^ 1)                               # sai một bit
    assert dut.irq_o.value == 1 and await tb.r(INTR_STATE) == I_BADPET
    assert await tb.r(WDT_BADPET) == 1
    await tb.w(INTR_STATE, I_BADPET)
    await tb.w(WDT_PET, 0)
    await tb.w(WDT_PET, M32)
    await tb.w(WDT_PET, 0x5045_5420)
    await tb.w(WDT_PET, MAGIC ^ 0x8000_0000)                     # chỉ khác ở bit cao
    await tb.w(WDT_PET, MAGIC ^ 0x0001_0000)
    assert await tb.r(WDT_BADPET) == 6
    c1 = await tb.r(WDT_COUNT)
    await tb.cycles(10)
    assert await tb.r(WDT_COUNT) > c1                            # pet sai không nạp lại
    # pet sai mãi: vẫn bark và bite
    await tb.until(lambda: tb.rst_rise, 200)
    # bão hòa
    tb = await mk(dut)
    for _ in range(260):
        await tb.w(WDT_PET, 0x1234)
    assert await tb.r(WDT_BADPET) == 255
    await tb.w(WDT_PET, 0x1234)
    assert await tb.r(WDT_BADPET) == 255
    # pet đúng khi watchdog tắt: không đổi gì; sau bite pet bị bỏ qua (COUNT đứng, rst giữ)
    await tb.w(WDT_PET, MAGIC)
    assert await tb.r(WDT_COUNT) == 0 and await tb.r(WDT_BADPET) == 255
    await tb.reset()
    await wdt_setup(tb, 5, 12)
    await tb.until(lambda: tb.rst_rise, 100)
    await tb.cycles(3)
    await tb.w(WDT_PET, MAGIC)
    assert await tb.r(WDT_COUNT) == 12 and dut.wdt_rst_o.value == 1


@cocotb.test()
async def test_wdt_race(dut):
    """REQ-WDT-008: đua giữa pet và hết giờ: quét độ trễ pet quanh BITE, pet thắng tick cùng cycle."""
    saw_bite = saw_save = False
    for dly in range(0, 16):
        tb = await mk(dut)
        await wdt_setup(tb, 5, 12)
        n = tb.last_write(WDT_CTRL)
        await tb.cycles(dly)
        await tb.w(WDT_PET, MAGIC)
        p = tb.last_write(WDT_PET)
        await tb.cycles(40)
        bit = bool(tb.rst_rise) and tb.rst_rise[0] == n + 12 + 1     # bite đúng thời điểm gốc (không phải sau pet)
        # pet ở mẫu p có hiệu lực ở R(p+1); tick cho bite ở R(n+12): pet thắng nếu p + 1 <= n + 12
        assert bit == (p + 1 > n + 12), f"dly {dly}: p-n = {p - n}, bite = {bit}"
        saw_bite |= bit
        saw_save |= not bit
    assert saw_bite and saw_save
    # pet cùng cycle với tick bark: bark không bắn
    saw = set()
    for dly in range(0, 10):
        tb = await mk(dut)
        await wdt_setup(tb, 6, 100)
        n = tb.last_write(WDT_CTRL)
        await tb.cycles(dly)
        await tb.w(WDT_PET, MAGIC)
        p = tb.last_write(WDT_PET)
        await tb.cycles(20)
        got = bool(tb.irq_rise) and tb.irq_rise[0] == n + 6 + 1
        assert got == (p + 1 > n + 6), f"dly {dly}"
        saw.add(got)
    assert saw == {True, False}


# ============================================================================= TEST-TIMER7: lock, pause
@cocotb.test()
async def test_wdt_lock(dut):
    """REQ-WDT-009: lock chốt trạng thái bật, en không tắt được tới reset; lock khi chưa bật bị bỏ qua."""
    tb = await mk(dut)
    # lock khi chưa active: bỏ qua
    await tb.w(WDT_CTRL, 2)
    assert await tb.r(WDT_CTRL) & 0x300 == 0
    await tb.w(WDT_CTRL, 0)
    await wdt_setup(tb, 8, 400)
    await tb.cycles(5)
    await tb.w(WDT_CTRL, 3)                                      # en + lock
    v = await tb.r(WDT_CTRL)
    assert v & 0x300 == 0x300, hex(v)
    await tb.w(WDT_CTRL, 0)                                      # cố tắt
    v = await tb.r(WDT_CTRL)
    assert v & 3 == 0 and v & 0x300 == 0x300                     # đọc lại 0 nhưng active vẫn 1
    c = await tb.r(WDT_COUNT)
    await tb.cycles(20)
    assert await tb.r(WDT_COUNT) > c
    await tb.w(WDT_CTRL, 2)
    await tb.cycles(20)
    assert await tb.r(WDT_COUNT) > c + 20
    await tb.reset()
    assert await tb.r(WDT_CTRL) == 0                             # reset mở khóa


@cocotb.test()
async def test_wdt_pause(dut):
    """REQ-WDT-010: wdt_pause_i = 1 dừng bộ đếm watchdog (không bark, không bite); timer thường vẫn chạy; pet vẫn nhận."""
    tb = await mk(dut)
    await wdt_setup(tb, 20, 40)
    await tb.cycles(10)
    dut.wdt_pause_i.value = 1
    await tb.cycles(2)
    c = await tb.r(WDT_COUNT)
    await tb.w(T_CMP[0], 1_000_000)
    await tb.w(T_CTRL[0], 1)
    await tb.cycles(200)
    assert await tb.r(WDT_COUNT) == c
    assert dut.wdt_rst_o.value == 0 and await tb.r(INTR_STATE) == 0
    assert await tb.r(T_COUNT[0]) > 190                          # timer 0 không bị pause
    await tb.w(WDT_PET, MAGIC)                                   # pet trong lúc pause
    assert await tb.r(WDT_COUNT) == 0
    dut.wdt_pause_i.value = 0
    await tb.cycles(30)
    assert await tb.r(INTR_STATE) == I_BARK
    # pause một cycle lẻ ngay trước bite làm lùi bite đúng một tick
    tb = await mk(dut)
    n = await wdt_setup(tb, 5, 12)
    await tb.until(lambda: tb.sample >= n + 8, 100)
    dut.wdt_pause_i.value = 1
    await tb.cycles(1)
    dut.wdt_pause_i.value = 0
    await tb.until(lambda: tb.rst_rise, 100)
    assert tb.rst_rise[0] - n == 12 + 1 + 1
    # pause từ reset
    tb = await mk(dut, pause=1)
    await wdt_setup(tb, 3, 6)
    await tb.cycles(100)
    assert dut.wdt_rst_o.value == 0 and await tb.r(WDT_COUNT) == 0
    dut.wdt_pause_i.value = 0
    await tb.cycles(20)
    assert dut.wdt_rst_o.value == 1


# ============================================================================= TEST-TIMER8: ngẫu nhiên
@cocotb.test()
async def test_random(dut):
    """REQ-FUNC-005: lưu lượng APB ngẫu nhiên (tham số nhỏ để hay chạm sự kiện), pause và reset ngẫu nhiên; lockstep."""
    seed = int(os.environ.get("TIMER_SEED", "1"))
    rnd = random.Random(seed)
    dut._log.info(f"seed = {seed}")
    tb = await mk(dut)

    async def pause_drv():
        while True:
            dut.wdt_pause_i.value = int(rnd.random() < 0.3)
            await tb.cycles(rnd.randint(1, 40))

    cocotb.start_soon(pause_drv())
    for it in range(1500):
        k = rnd.random()
        if k < 0.04:
            await tb.reset(pause=int(dut.wdt_pause_i.value))
            continue
        if k < 0.10:
            await tb.cycles(rnd.randint(1, 60))
            continue
        addr = rnd.choice(REG_ADDRS)
        if rnd.random() < 0.45:
            await tb.r(addr)
            continue
        if addr == PRESCALE:
            v = rnd.choice([0, 0, 1, 2, 5, rnd.getrandbits(16)])
        elif addr == INTR_STATE:
            v = rnd.getrandbits(4)
        elif addr == INTR_ENABLE:
            v = rnd.getrandbits(4)
        elif addr in T_CTRL:
            v = rnd.getrandbits(2) | (int(rnd.random() < 0.3) << 2) | (rnd.getrandbits(1) << 8)
        elif addr == WDT_CTRL:
            v = rnd.getrandbits(2) | (rnd.getrandbits(1) << 8)
        elif addr in T_CMP:
            v = rnd.choice([0, 1, 2, 3, 7, 20, rnd.getrandbits(32)])
        elif addr in (WDT_BARK, WDT_BITE):
            v = rnd.choice([0, 1, 3, 10, 25, 60, 200, rnd.getrandbits(32)])
        elif addr == WDT_PET:
            v = MAGIC if rnd.random() < 0.6 else rnd.getrandbits(32)
        else:
            v = rnd.getrandbits(32)
        await tb.w(addr, v)
    assert tb.intr_cnt > 500


# ============================================================================= TEST-TIMER10: chế độ 64 bit (D91)
def _force_count64(dut, tb, value):
    """Nạp thẳng bộ đếm 64 bit (RTL và mô hình cùng lúc) để kiểm tràn nửa thấp sang nửa cao. None nếu không truy cập được."""
    try:
        dut.u_count64.count_q.value = value
    except AttributeError:
        return False
    tb.model.c64 = value
    return True


@cocotb.test()
async def test_mode64(dut):
    """TIMER10: irq_timer_o = en & mode64 & COUNT64 >= CMP64 (mức); COUNT ghép từ hai thanh ghi; en = 0 xóa; tràn 32 → 64; lockstep."""
    tb = await mk(dut)
    EN64 = 0b101                                              # en | mode64
    # 1) đếm tới CMP64 nhỏ
    await tb.w(T_CMP[1], 0)
    await tb.w(T_CMP[0], 10)
    assert int(dut.irq_timer_o.value) == 0
    await tb.w(T_CTRL[0], EN64)
    t0 = tb.last_write(T_CTRL[0])
    await tb.until(lambda: int(dut.irq_timer_o.value) == 1, 40)
    assert 10 <= tb.sample - t0 <= 13, f"irq_timer_o lên sau {tb.sample - t0} mẫu"
    assert (await tb.r(T_CTRL[0])) == EN64                    # mode64 đọc lại, done = 0, per = 0
    assert (await tb.r(T_COUNT[1])) == 0 and (await tb.r(T_COUNT[0])) >= 10
    assert (await tb.r(INTR_STATE)) == 0, "chế độ 64 bit không đặt INTR_STATE"
    # 2) mức: tăng CMP thì hạ, giảm CMP thì lên lại
    await tb.w(T_CMP[0], 1000)
    await tb.cycles(3)
    assert int(dut.irq_timer_o.value) == 0
    await tb.w(T_CMP[0], 5)
    await tb.cycles(3)
    assert int(dut.irq_timer_o.value) == 1
    # 3) en = 0 xóa COUNT64 và hạ mức
    await tb.w(T_CTRL[0], 0b100)
    await tb.cycles(3)
    assert int(dut.irq_timer_o.value) == 0
    assert (await tb.r(T_COUNT[0])) == 0 and (await tb.r(T_COUNT[1])) == 0
    # 4) tràn từ nửa thấp sang nửa cao
    if _force_count64(dut, tb, 0):
        await tb.w(T_CTRL[0], 0b100)                          # en = 0 (giữ mode64)
        await tb.w(T_CMP[1], 1)
        await tb.w(T_CMP[0], 3)                               # CMP64 = 0x1_0000_0003
        await tb.w(T_CTRL[0], EN64)
        assert _force_count64(dut, tb, 0x0000_0000_FFFF_FFF8)
        await tb.cycles(1)
        assert int(dut.irq_timer_o.value) == 0
        await tb.until(lambda: int(dut.irq_timer_o.value) == 1, 40)
        assert (await tb.r(T_COUNT[1])) == 1, "nửa cao phải nhận số nhớ"
        # tràn 64 bit: về 0 thì mức hạ
        assert _force_count64(dut, tb, 0xFFFF_FFFF_FFFF_FFF8)
        await tb.cycles(2)
        assert int(dut.irq_timer_o.value) == 1
        await tb.until(lambda: int(dut.irq_timer_o.value) == 0, 40)
    # 5) quay lại chế độ 32 bit: kênh 32 bit chạy lại bình thường, irq_timer_o = 0
    await tb.w(T_CTRL[0], 0)
    await tb.w(T_CMP[0], 6)
    await tb.w(T_CMP[1], 0)                                   # CMP64 = 6 nhỏ: nếu bộ đếm 64 bit lỡ chạy thì mức sẽ lên
    await tb.w(T_CTRL[0], 0b001)                              # one-shot, 32 bit
    await tb.cycles(20)
    assert int(dut.irq_timer_o.value) == 0
    assert (await tb.r(INTR_STATE)) & I_T0, "kênh 32 bit phải đặt INTR_STATE.timer0"
    assert (await tb.r(T_CTRL[0])) & (1 << 8), "done"
    # 6) kênh 1 không bị ảnh hưởng ở chế độ 32 bit
    await tb.w(T_CMP[1], M32)
    await tb.w(T_CTRL[1], 0b011)
    await tb.cycles(5)
    assert (await tb.r(T_COUNT[1])) > 0
