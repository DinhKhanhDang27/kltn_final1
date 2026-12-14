"""Testbench cocotb cho khối thanh ghi sinh bởi reggen (CLAUDE.md, quy tắc hạ tầng 11).

Chạy trên wrapper cổng phẳng <ip>_reg_top_tbw (reggen.py tbw). Vị trí bit của reg2hw/hw2reg đọc từ
<ip>_layout.json (đường dẫn qua biến môi trường REGGEN_LAYOUT), nên dùng chung cho mọi file .yml.

Mọi kiểm tra đối chiếu với mô hình Python RegModel (ngữ nghĩa ghi trong docstring của reggen.py):
  rw / ro / wo(+_qe) / w1c (set thắng xóa) / w1p / hw_re (xung sau lần đọc) / PSLVERR.
"""
import json
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, NextTimeStep, ReadOnly, RisingEdge

LAYOUT = json.load(open(os.environ["REGGEN_LAYOUT"]))
AW = LAYOUT["addr_width"]


def fmask(f):
    return ((1 << (f["msb"] - f["lsb"] + 1)) - 1) << f["lsb"]


class RegModel:
    """Mô hình tham chiếu: giá trị field có thanh ghi (rw, wo, w1c) + giá trị phần cứng cấp (ro)."""

    def __init__(self):
        self.q = {}
        for r in LAYOUT["regs"]:
            for f in r["fields"]:
                if f["access"] in ("rw", "wo", "w1c"):
                    self.q[(r["name"], f["name"])] = f["reset"]
        self.hw = {}                                   # giá trị ro hiện tại (tb điều khiển)

    def read(self, r):
        v = 0
        for f in r["fields"]:
            w = f["msb"] - f["lsb"] + 1
            if f["access"] in ("rw", "w1c"):
                v |= self.q[(r["name"], f["name"])] << f["lsb"]
            elif f["access"] == "ro":
                v |= (self.hw.get((r["name"], f["name"]), 0) & ((1 << w) - 1)) << f["lsb"]
        return v

    def write(self, r, data):
        pulses = {}
        for f in r["fields"]:
            w = f["msb"] - f["lsb"] + 1
            fv = (data >> f["lsb"]) & ((1 << w) - 1)
            k = (r["name"], f["name"])
            if f["access"] in ("rw", "wo"):
                self.q[k] = fv
            elif f["access"] == "w1c":
                self.q[k] &= ~fv
            elif f["access"] == "w1p":
                pulses[k] = fv
        return pulses


class Tb:
    def __init__(self, dut):
        self.d = dut
        self.m = RegModel()
        self.r2h = LAYOUT["reg2hw"]
        self.h2r = LAYOUT["hw2reg"]
        self.hw2reg = 0
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())

    async def reset(self):
        d = self.d
        for s in ("psel_i", "penable_i", "pwrite_i", "paddr_i", "pwdata_i", "pstrb_i", "pprot_i", "hw2reg_i"):
            getattr(d, s).value = 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_ni.value = 1
        await RisingEdge(d.clk_i)

    # ---------------------------------------------------------------- tín hiệu phần cứng
    def r2h_get(self, name):
        p = self.r2h[name]
        return (int(self.d.reg2hw_o.value) >> p["lsb"]) & ((1 << p["width"]) - 1)

    def h2r_set(self, name, val):
        p = self.h2r[name]
        m = ((1 << p["width"]) - 1) << p["lsb"]
        self.hw2reg = (self.hw2reg & ~m) | ((val << p["lsb"]) & m)
        self.d.hw2reg_i.value = self.hw2reg

    def set_ro(self, rname, fname, val):
        self.h2r_set(f"{rname.lower()}_{fname}", val)
        self.m.hw[(rname, fname)] = val

    # ---------------------------------------------------------------- APB
    async def apb(self, addr, write=False, data=0, strb=0xF, prot=0):
        """Một giao dịch APB (setup + access). Trả (prdata, pslverr) lấy ở pha access."""
        d = self.d
        await NextTimeStep()  # thoát pha ReadOnly (nếu coroutine trước kết thúc ở đó) trước khi lái tín hiệu
        d.psel_i.value, d.penable_i.value = 1, 0
        d.pwrite_i.value, d.paddr_i.value = int(write), addr
        d.pwdata_i.value, d.pstrb_i.value, d.pprot_i.value = data, strb, prot
        await RisingEdge(d.clk_i)
        d.penable_i.value = 1
        await ReadOnly()
        assert int(d.pready_o.value) == 1, "PREADY phải luôn = 1"
        rdata, err = int(d.prdata_o.value), int(d.pslverr_o.value)
        await RisingEdge(d.clk_i)
        d.psel_i.value, d.penable_i.value = 0, 0
        return rdata, err

    def reg(self, name):
        return next(r for r in LAYOUT["regs"] if r["name"] == name)

    async def check_r2h(self):
        """reg2hw phải phản ánh giá trị mô hình cho rw/wo/w1c."""
        await ReadOnly()
        for r in LAYOUT["regs"]:
            for f in r["fields"]:
                if f["access"] in ("rw", "wo", "w1c"):
                    got = self.r2h_get(f"{r['name'].lower()}_{f['name']}")
                    assert got == self.m.q[(r["name"], f["name"])], f"reg2hw {r['name']}.{f['name']}"


# ===================================================================== tests
@cocotb.test()
async def test_reset_values(dut):
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for f in r["fields"]:
            if f["access"] == "ro":
                tb.set_ro(r["name"], f["name"], random.getrandbits(f["msb"] - f["lsb"] + 1))
        rd, err = await tb.apb(r["offset"])
        assert err == 0 and rd == tb.m.read(r), f"{r['name']}: đọc 0x{rd:x}, mong 0x{tb.m.read(r):x}"
    await tb.check_r2h()


@cocotb.test()
async def test_rw_readback(dut):
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for _ in range(4):
            v = random.getrandbits(32)
            _, err = await tb.apb(r["offset"], True, v)
            assert err == 0
            tb.m.write(r, v)
            rd, _ = await tb.apb(r["offset"])
            assert rd == tb.m.read(r), f"{r['name']}: đọc 0x{rd:x}, mong 0x{tb.m.read(r):x}"
            await tb.check_r2h()
            await RisingEdge(dut.clk_i)


@cocotb.test()
async def test_wo_qe_pulse(dut):
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for f in [f for f in r["fields"] if f["access"] == "wo"]:
            n = f"{r['name'].lower()}_{f['name']}"
            v = random.getrandbits(32)
            # theo dõi _qe trong 6 cycle quanh lần ghi
            seen = []

            async def mon():
                for _ in range(6):
                    await RisingEdge(dut.clk_i)
                    await ReadOnly()
                    seen.append((tb.r2h_get(f"{n}_qe"), tb.r2h_get(n)))
            t = cocotb.start_soon(mon())
            await tb.apb(r["offset"], True, v)
            await t
            exp = (v & fmask(f)) >> f["lsb"]
            pulses = [i for i, (qe, _) in enumerate(seen) if qe]
            assert len(pulses) == 1, f"{n}_qe phải xung đúng 1 cycle, thấy {seen}"
            assert seen[pulses[0]][1] == exp, f"{n} phải có giá trị mới khi _qe = 1"
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) == 0, "field wo phải đọc ra 0"


@cocotb.test()
async def test_w1c_hw_clear(dut):
    """Field w1c có hw_clr: phần cứng xóa bit qua <n>_hwclr; chỉ xóa đúng bit được chỉ định; set cùng cycle thắng."""
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for f in [f for f in r["fields"] if f["access"] == "w1c" and f.get("hw_clr")]:
            n = f"{r['name'].lower()}_{f['name']}"
            w = f["msb"] - f["lsb"] + 1
            allb = (1 << w) - 1
            tb.h2r_set(f"{n}_set", allb)
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{n}_set", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == allb
            tb.h2r_set(f"{n}_hwclr", 1)                  # chỉ xóa bit 0
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{n}_hwclr", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == allb & ~1, "hwclr chỉ được xóa bit chỉ định"
            tb.h2r_set(f"{n}_hwclr", allb)               # xóa hết
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{n}_hwclr", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == 0, "hwclr phải xóa hết bit"
            tb.h2r_set(f"{n}_set", 1)                    # set và hwclr cùng cycle → set thắng
            tb.h2r_set(f"{n}_hwclr", allb)
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{n}_set", 0)
            tb.h2r_set(f"{n}_hwclr", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == 1, "set phải thắng hwclr cùng cycle"
            await tb.apb(r["offset"], True, fmask(f))    # dọn
            tb.m.q[(r["name"], f["name"])] = 0


@cocotb.test()
async def test_w1c_set_clear_priority(dut):
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for f in [f for f in r["fields"] if f["access"] == "w1c"]:
            n = f"{r['name'].lower()}_{f['name']}"
            allb = (1 << (f["msb"] - f["lsb"] + 1)) - 1
            tb.h2r_set(f"{n}_set", allb)                 # phần cứng đặt mọi bit
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{n}_set", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == allb, "set phải đặt bit"
            await tb.apb(r["offset"], True, 0)            # ghi 0: giữ nguyên
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == allb, "ghi 0 không được xóa"
            await tb.apb(r["offset"], True, 1 << f["lsb"])  # ghi 1 vào bit thấp nhất: chỉ xóa bit đó
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == allb & ~1, "ghi 1 phải xóa đúng bit đó"
            # set và xóa cùng cycle → set thắng
            d = dut
            d.psel_i.value, d.penable_i.value, d.pwrite_i.value = 1, 0, 1
            d.paddr_i.value, d.pwdata_i.value, d.pstrb_i.value = r["offset"], fmask(f), 0xF
            await RisingEdge(d.clk_i)
            d.penable_i.value = 1
            tb.h2r_set(f"{n}_set", 1)
            await RisingEdge(d.clk_i)
            d.psel_i.value, d.penable_i.value = 0, 0
            tb.h2r_set(f"{n}_set", 0)
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) >> f["lsb"] == 1, "set phải thắng lệnh xóa cùng cycle"
            await tb.apb(r["offset"], True, fmask(f))     # dọn
            tb.m.q[(r["name"], f["name"])] = 0


@cocotb.test()
async def test_w1p_pulse(dut):
    tb = Tb(dut)
    await tb.reset()
    for r in LAYOUT["regs"]:
        for f in [f for f in r["fields"] if f["access"] == "w1p"]:
            n = f"{r['name'].lower()}_{f['name']}"
            seen = []

            async def mon():
                for _ in range(6):
                    await RisingEdge(dut.clk_i)
                    await ReadOnly()
                    seen.append(tb.r2h_get(n))
            t = cocotb.start_soon(mon())
            await tb.apb(r["offset"], True, fmask(f))
            await t
            assert sum(1 for v in seen if v) == 1, f"{n} phải xung đúng 1 cycle, thấy {seen}"
            rd, _ = await tb.apb(r["offset"])
            assert (rd & fmask(f)) == 0, "field w1p phải đọc ra 0"


@cocotb.test()
async def test_hw_re_pulse(dut):
    tb = Tb(dut)
    await tb.reset()
    regs = [r for r in LAYOUT["regs"] if r["hw_re"]]
    if not regs:
        # IP thật có thể không có thanh ghi hw_re; chỉ file mẫu (REGGEN_DEMO = 1) bắt buộc phải có
        assert os.environ.get("REGGEN_DEMO") != "1", "file mẫu phải có thanh ghi hw_re"
        return
    for r in regs:
        n = f"{r['name'].lower()}_re"
        seen = []

        async def mon():
            for _ in range(6):
                await RisingEdge(dut.clk_i)
                await ReadOnly()
                seen.append(tb.r2h_get(n))
        t = cocotb.start_soon(mon())
        await tb.apb(r["offset"])
        await t
        assert sum(seen) == 1, f"{n} phải xung đúng 1 cycle sau lần đọc, thấy {seen}"
        # lần đọc lỗi (ghi thiếu strobe không áp dụng cho đọc; dùng địa chỉ lệch) không được tạo xung
        seen.clear()
        t = cocotb.start_soon(mon())
        _, err = await tb.apb(r["offset"] + 1)
        await t
        assert err == 1 and sum(seen) == 0, "đọc lỗi không được tạo xung _re"


@cocotb.test()
async def test_pslverr(dut):
    tb = Tb(dut)
    await tb.reset()
    used = {r["offset"] for r in LAYOUT["regs"]}
    free = [a for a in range(0, 1 << AW, 4) if a not in used]
    for a in random.sample(free, min(8, len(free))):
        rd, err = await tb.apb(a)
        assert err == 1 and rd == 0, f"đọc 0x{a:x} không có thanh ghi phải lỗi"
        _, err = await tb.apb(a, True, random.getrandbits(32))
        assert err == 1
    target = next(r for r in LAYOUT["regs"] if any(f["access"] == "rw" for f in r["fields"]))
    before = tb.m.read(target)
    _, err = await tb.apb(target["offset"] + 2, True, 0xFFFFFFFF)   # lệch địa chỉ
    assert err == 1
    await tb.apb(target["offset"], True, 0xFFFFFFFF)                 # đặt dữ liệu khác 0 vào thanh ghi
    tb.m.write(target, 0xFFFFFFFF)
    before = tb.m.read(target)
    assert before != 0
    rd, err = await tb.apb(target["offset"], True, 0, strb=0x3)       # thiếu strobe
    assert err == 1 and rd == 0, "giao dịch lỗi không được lộ dữ liệu thanh ghi (PRDATA = 0)"
    rd, err = await tb.apb(target["offset"], strb=0x3)              # đọc: strobe không xét
    assert err == 0 and rd == before, "giao dịch lỗi không được thay đổi thanh ghi"
    _, err = await tb.apb(target["offset"], prot=0b111)             # PPROT bị bỏ qua
    assert err == 0
    await tb.check_r2h()


@cocotb.test()
async def test_random_vs_model(dut):
    """2000 thao tác ngẫu nhiên (đọc/ghi/lỗi/phần cứng đổi ro, đặt w1c), so với mô hình sau mỗi bước."""
    random.seed(int(os.environ.get("SEED", "7")))
    tb = Tb(dut)
    await tb.reset()
    regs = LAYOUT["regs"]
    ro_f = [(r, f) for r in regs for f in r["fields"] if f["access"] == "ro"]
    w1c_f = [(r, f) for r in regs for f in r["fields"] if f["access"] == "w1c"]
    for _ in range(2000):
        op = random.random()
        r = random.choice(regs)
        if op < 0.35:
            v = random.getrandbits(32)
            _, err = await tb.apb(r["offset"], True, v)
            assert err == 0
            tb.m.write(r, v)
        elif op < 0.75:
            rd, err = await tb.apb(r["offset"])
            assert err == 0 and rd == tb.m.read(r), f"{r['name']}: 0x{rd:x} ≠ 0x{tb.m.read(r):x}"
        elif op < 0.85:
            _, err = await tb.apb(r["offset"], True, random.getrandbits(32), strb=random.choice([0, 1, 7, 0xE]))
            assert err == 1                                  # ghi thiếu strobe: lỗi, không đổi gì
        elif op < 0.93 and ro_f:
            rr, f = random.choice(ro_f)
            tb.set_ro(rr["name"], f["name"], random.getrandbits(f["msb"] - f["lsb"] + 1))
        elif w1c_f:
            rr, f = random.choice(w1c_f)
            bits = random.getrandbits(f["msb"] - f["lsb"] + 1)
            tb.h2r_set(f"{rr['name'].lower()}_{f['name']}_set", bits)
            await RisingEdge(dut.clk_i)
            tb.h2r_set(f"{rr['name'].lower()}_{f['name']}_set", 0)
            tb.m.q[(rr["name"], f["name"])] |= bits
        await tb.check_r2h()
        await RisingEdge(dut.clk_i)
