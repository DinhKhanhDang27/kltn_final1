"""Testbench cocotb cho dmi_axi (D109): trình lái DMI tự viết + AxiRam (cocotbext-axi, D96).

Hành vi kỳ vọng lấy từ Debug Spec 0.13.2 §3.12.1, §3.12.2, §3.12.18, §3.12.19, §3.12.23 và SPEC BLK-DMIAXI-001,
viết độc lập với RTL (mô hình SbaModel bên dưới).

Nhóm test: DA1 giá trị reset + dmactive · DA2 ghi/đọc một word · DA3 sbreadonaddr · DA4 sbreadondata + tự tăng ·
DA5 ghi liên tiếp tự tăng · DA6 lỗi cỡ (4) và lệch (3) · DA7 lỗi bus (DECERR 2, SLVERR 7), dính, w1c, chặn lệnh ·
DA8 sbbusyerror khi slave chậm · DA9 ndmreset đúng 1 chu kỳ · DA10 reset hệ thống hủy giao dịch · DA11 soak ngẫu
nhiên so với mô hình.
Monitor (mọi test, mỗi cycle): payload AW/W/AR ổn định khi valid chờ ready; trường AXI cố định (len 0, size 2,
INCR, wstrb F, wlast 1, id 0, prot 0); không valid AXI khi rst_sys_ni = 0; tối đa một giao dịch đang bay.
Quy ước: lái đầu vào sau sườn lên (+1 ns), lấy mẫu ở sườn xuống.
"""
import itertools
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotbext.axi import AxiBus, AxiRam

# Địa chỉ DMI và trường (Debug Spec 0.13.2)
DMCONTROL, DMSTATUS, SBCS, SBADDRESS0, SBDATA0 = 0x10, 0x11, 0x38, 0x39, 0x3C
OP_READ, OP_WRITE = 1, 2
SBBUSYERROR, SBBUSY, SBREADONADDR, SBAUTOINC, SBREADONDATA = 1 << 22, 1 << 21, 1 << 20, 1 << 16, 1 << 15
RAM_SIZE = 1 << 16


def sbcs_word(readonaddr=0, access=2, autoinc=0, readondata=0, clr_busyerr=0, clr_err=0):
    return ((clr_busyerr << 22) | (readonaddr << 20) | ((access & 7) << 17) | (autoinc << 16)
            | (readondata << 15) | ((clr_err & 7) << 12))


def sberror(v):
    return (v >> 12) & 7


class SbaModel:
    """Mô hình tham chiếu tập con SBA (đồng bộ: giao dịch bus hoàn tất ngay)."""

    def __init__(self):
        self.dmactive = 0
        self.reset_sba()
        self.mem = {}

    def reset_sba(self):
        self.busyerr, self.readonaddr, self.access, self.autoinc, self.readondata = 0, 0, 2, 0, 0
        self.err, self.addr, self.data = 0, 0, 0

    def sbcs(self):
        return ((1 << 29) | (self.busyerr << 22) | (self.readonaddr << 20) | (self.access << 17)
                | (self.autoinc << 16) | (self.readondata << 15) | (self.err << 12) | (32 << 5) | 0b00100)

    def _bus(self, write, addr, resp):
        if self.access != 2:
            self.err = 4
            return
        if addr & 3:
            self.err = 3
            return
        if write:
            self.mem[addr] = self.data  # inject_resp chỉ đổi mã phản hồi: AxiRam vẫn lưu dữ liệu
        if resp in (2, 3):
            self.err = 2 if resp == 3 else 7
            return
        if not write:
            self.data = self.mem.get(addr, 0)
        if self.autoinc:
            self.addr = (self.addr + 4) & 0xFFFFFFFF

    def ok(self):
        return self.dmactive and not self.busyerr and self.err == 0

    def write(self, a, v, resp=0):
        if a == DMCONTROL:
            self.dmactive = v & 1
            if not self.dmactive:
                self.reset_sba()
            return
        if not self.dmactive:
            return
        if a == SBCS:
            if v & SBBUSYERROR:
                self.busyerr = 0
            self.readonaddr, self.access = (v >> 20) & 1, (v >> 17) & 7
            self.autoinc, self.readondata = (v >> 16) & 1, (v >> 15) & 1
            self.err &= ~((v >> 12) & 7)
        elif a == SBADDRESS0:
            self.addr = v
            if self.readonaddr and self.ok():
                self._bus(False, self.addr, resp)
        elif a == SBDATA0:
            if self.ok():
                self.data = v
                self._bus(True, self.addr, resp)

    def read(self, a, resp=0):
        val = {DMCONTROL: self.dmactive, DMSTATUS: 0x82, SBCS: self.sbcs() if self.dmactive else
               ((1 << 29) | (2 << 17) | (32 << 5) | 4), SBADDRESS0: self.addr, SBDATA0: self.data}.get(a, 0)
        if a == SBDATA0 and self.dmactive and self.readondata and self.ok():
            self._bus(False, self.addr, resp)
        return val


class Tb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 10, unit="ns").start())
        self.ram = None  # tạo trong reset(), sau cạnh xuống của rst_ni (trước đó valid còn X)
        self.violations = []
        self.ndm_pulses = []
        self.aw_count = self.w_count = self.ar_count = 0
        self.resp_ready_random = False
        cocotb.start_soon(self._monitor())

    async def reset(self):
        d = self.dut
        d.dmi_req_valid.value, d.dmi_req_addr.value, d.dmi_req_data.value, d.dmi_req_op.value = 0, 0, 0, 0
        d.dmi_resp_ready.value = 1
        d.inject_resp.value = 0
        d.rst_sys_ni.value = 1
        d.rst_ni.value = 1
        await Timer(3, unit="ns")
        d.rst_ni.value = 0  # cạnh xuống cho Verilator (CLAUDE.md 7.4)
        await Timer(1, unit="ns")
        if self.ram is None:
            self.ram = AxiRam(AxiBus.from_prefix(d, "m_axi"), d.clk_i, d.rst_ni, reset_active_level=False,
                              size=RAM_SIZE)
        await ClockCycles(d.clk_i, 4)
        d.rst_ni.value = 1
        await ClockCycles(d.clk_i, 2)

    def pause_all(self, gen_factory):
        for ch in (self.ram.write_if.aw_channel, self.ram.write_if.w_channel, self.ram.write_if.b_channel,
                   self.ram.read_if.ar_channel, self.ram.read_if.r_channel):
            ch.set_pause_generator(gen_factory())

    async def _monitor(self):
        d = self.dut
        pend = {}
        cyc = 0
        while True:
            await FallingEdge(d.clk_i)
            cyc += 1
            if int(d.ndmreset.value):
                self.ndm_pulses.append(cyc)
            if not int(d.rst_ni.value):
                pend = {}
                continue
            awv, wv, arv = int(d.m_axi_awvalid.value), int(d.m_axi_wvalid.value), int(d.m_axi_arvalid.value)
            if not int(d.rst_sys_ni.value) and (awv or wv or arv or int(d.m_axi_bready.value)
                                                 or int(d.m_axi_rready.value)):
                self.violations.append("AXI valid/ready khi rst_sys_ni = 0")
            if arv and (awv or wv):
                self.violations.append("đọc và ghi cùng lúc")
            if awv and (int(d.m_axi_awlen.value) or int(d.m_axi_awsize.value) != 2
                        or int(d.m_axi_awburst.value) != 1 or int(d.m_axi_awid.value)
                        or int(d.m_axi_awprot.value)):
                self.violations.append("trường AW sai")
            if wv and (int(d.m_axi_wstrb.value) != 0xF or not int(d.m_axi_wlast.value)):
                self.violations.append("trường W sai")
            if arv and (int(d.m_axi_arlen.value) or int(d.m_axi_arsize.value) != 2
                        or int(d.m_axi_arburst.value) != 1 or int(d.m_axi_arid.value)
                        or int(d.m_axi_arprot.value)):
                self.violations.append("trường AR sai")
            if awv and int(d.m_axi_awready.value):
                self.aw_count += 1
            if wv and int(d.m_axi_wready.value):
                self.w_count += 1
            if arv and int(d.m_axi_arready.value):
                self.ar_count += 1
            for ch, sigs in (("aw", ("awaddr",)), ("w", ("wdata",)), ("ar", ("araddr",))):
                v = int(getattr(d, f"m_axi_{ch}valid").value)
                cur = tuple(int(getattr(d, f"m_axi_{s}").value) for s in sigs)
                if ch in pend and not (v and cur == pend[ch]):
                    self.violations.append(f"{ch}: valid/payload đổi khi chờ ready")
                    pend.pop(ch)
                if v and not int(getattr(d, f"m_axi_{ch}ready").value):
                    pend[ch] = cur
                else:
                    pend.pop(ch, None)

    def check(self):
        assert not self.violations, "; ".join(self.violations[:4])

    async def dmi(self, addr, op, data=0, timeout=50):
        """Một giao dịch DMI: trả dữ liệu phản hồi."""
        d = self.dut
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")
        d.dmi_req_valid.value, d.dmi_req_addr.value, d.dmi_req_data.value, d.dmi_req_op.value = 1, addr, data, op
        for _ in range(timeout):
            await FallingEdge(d.clk_i)
            if int(d.dmi_req_ready.value):
                break
        else:
            raise AssertionError("DMI req không được nhận")
        await RisingEdge(d.clk_i)
        await Timer(1, unit="ns")
        d.dmi_req_valid.value = 0
        for _ in range(timeout):
            if self.resp_ready_random:
                d.dmi_resp_ready.value = random.random() < 0.5
            await FallingEdge(d.clk_i)
            if int(d.dmi_resp_valid.value) and int(d.dmi_resp_ready.value):
                assert int(d.dmi_resp_resp.value) == 0, "resp DMI khác 0"
                val = int(d.dmi_resp_data.value)
                await RisingEdge(d.clk_i)
                await Timer(1, unit="ns")
                d.dmi_resp_ready.value = 1
                return val
            await RisingEdge(d.clk_i)
            await Timer(1, unit="ns")
        raise AssertionError("không có phản hồi DMI")

    async def wr(self, addr, data):
        await self.dmi(addr, OP_WRITE, data)

    async def rd(self, addr):
        return await self.dmi(addr, OP_READ)

    async def wait_idle(self, timeout=400):
        for _ in range(timeout):
            v = await self.rd(SBCS)
            if not v & SBBUSY:
                return v
        raise AssertionError("sbbusy không về 0")

    async def activate(self, **kw):
        await self.wr(DMCONTROL, 1)
        await self.wr(SBCS, sbcs_word(**kw))

    async def bus_write(self, addr, val):
        await self.wr(SBADDRESS0, addr)
        await self.wait_idle()  # sbreadonaddr = 1 thì ghi địa chỉ đã phát một lần đọc
        await self.wr(SBDATA0, val)
        return await self.wait_idle()

    async def bus_read(self, addr):
        """sbreadonaddr phải đang bật."""
        await self.wr(SBADDRESS0, addr)
        v = await self.wait_idle()
        return await self.rd(SBDATA0), v


async def setup(dut):
    random.seed(int(os.environ.get("SEED", "31")))
    tb = Tb(dut)
    await tb.reset()
    return tb


SBCS_RESET = (1 << 29) | (2 << 17) | (32 << 5) | 0b00100


@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_da1_reset_dmactive(dut):
    """DA1: giá trị reset; dmactive = 0 khóa SBA và đưa thanh ghi SBA về reset."""
    tb = await setup(dut)
    assert await tb.rd(DMCONTROL) == 0
    assert await tb.rd(DMSTATUS) == 0x82
    assert await tb.rd(SBCS) == SBCS_RESET
    assert await tb.rd(0x12) == 0 and await tb.rd(0x7F) == 0
    # dmactive = 0: ghi sbcs/sbaddress0/sbdata0 không có tác dụng, không phát bus
    await tb.wr(SBCS, sbcs_word(readonaddr=1, autoinc=1))
    await tb.wr(SBADDRESS0, 0x40)
    await tb.wr(SBDATA0, 0x1234)
    assert await tb.rd(SBCS) == SBCS_RESET and await tb.rd(SBADDRESS0) == 0
    await ClockCycles(dut.clk_i, 10)
    assert tb.aw_count == tb.ar_count == 0
    # bật dmactive rồi cấu hình, tắt lại thì về reset
    await tb.activate(readonaddr=1, autoinc=1)
    assert await tb.rd(DMCONTROL) == 1
    await tb.wr(SBADDRESS0, 0x80)
    await tb.wait_idle()
    assert await tb.rd(SBCS) == SBCS_RESET | SBREADONADDR | SBAUTOINC
    await tb.wr(DMCONTROL, 0)
    await ClockCycles(dut.clk_i, 2)
    await tb.wr(DMCONTROL, 1)
    assert await tb.rd(SBCS) == SBCS_RESET and await tb.rd(SBADDRESS0) == 0 and await tb.rd(SBDATA0) == 0
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_da2_single_rw(dut):
    """DA2: ghi qua sbdata0 có trong RAM; đọc lại qua sbreadonaddr; không tự tăng khi tắt autoincrement."""
    tb = await setup(dut)
    await tb.activate(readonaddr=1)
    ref = {}
    for _ in range(20):
        a = 4 * random.randrange(0, RAM_SIZE // 4)
        v = random.getrandbits(32)
        st = await tb.bus_write(a, v)
        assert sberror(st) == 0
        ref[a] = v
        assert int.from_bytes(tb.ram.read(a, 4), "little") == v
        assert await tb.rd(SBADDRESS0) == a, "địa chỉ bị tăng khi tắt autoincrement"
    for a, v in ref.items():
        got, st = await tb.bus_read(a)
        assert got == v and sberror(st) == 0, f"{a:#x}: {got:#x} != {v:#x}"
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_da3_readonaddr(dut):
    """DA3: sbreadonaddr = 0 thì ghi sbaddress0 không đọc bus; = 1 thì đọc ngay ở địa chỉ mới."""
    tb = await setup(dut)
    tb.ram.write(0x100, (0xCAFEF00D).to_bytes(4, "little"))
    tb.ram.write(0x104, (0x0BADBEEF).to_bytes(4, "little"))
    await tb.activate(readonaddr=0)
    await tb.wr(SBADDRESS0, 0x100)
    await tb.wait_idle()
    assert tb.ar_count == 0 and await tb.rd(SBDATA0) == 0
    await tb.wr(SBCS, sbcs_word(readonaddr=1))
    await tb.wr(SBADDRESS0, 0x104)
    await tb.wait_idle()
    assert tb.ar_count == 1 and await tb.rd(SBDATA0) == 0x0BADBEEF
    await tb.wr(SBADDRESS0, 0x100)
    await tb.wait_idle()
    assert await tb.rd(SBDATA0) == 0xCAFEF00D
    assert tb.ar_count == 2, "đọc sbdata0 khi sbreadondata = 0 không được phát bus"
    tb.check()


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_da4_readondata_autoinc(dut):
    """DA4: sbreadonaddr + sbreadondata + autoincrement: đọc liên tiếp một vùng bằng chuỗi đọc sbdata0."""
    tb = await setup(dut)
    n = 24
    words = [random.getrandbits(32) for _ in range(n)]
    for i, w in enumerate(words):
        tb.ram.write(0x2000 + 4 * i, w.to_bytes(4, "little"))
    await tb.activate(readonaddr=1, readondata=1, autoinc=1)
    await tb.wr(SBADDRESS0, 0x2000)
    got = []
    for _ in range(n):
        await tb.wait_idle()
        got.append(await tb.rd(SBDATA0))
    assert got == words
    st = await tb.wait_idle()
    assert sberror(st) == 0
    # n + 1 lần đọc bus (một do sbaddress0, n do sbdata0), địa chỉ tăng theo
    assert tb.ar_count == n + 1 and await tb.rd(SBADDRESS0) == 0x2000 + 4 * (n + 1)
    tb.check()


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_da5_write_autoinc(dut):
    """DA5: autoincrement khi ghi: chuỗi ghi sbdata0 lấp một vùng liên tiếp; DMI resp_ready ngẫu nhiên."""
    tb = await setup(dut)
    tb.resp_ready_random = True
    await tb.activate(autoinc=1)
    await tb.wr(SBADDRESS0, 0x3000)
    words = [random.getrandbits(32) for _ in range(32)]
    for w in words:
        await tb.wr(SBDATA0, w)
        await tb.wait_idle()
    for i, w in enumerate(words):
        assert int.from_bytes(tb.ram.read(0x3000 + 4 * i, 4), "little") == w
    assert await tb.rd(SBADDRESS0) == 0x3000 + 4 * len(words)
    assert tb.aw_count == tb.w_count == len(words)
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_da6_size_align_errors(dut):
    """DA6: sbaccess ≠ 2 → sberror 4; địa chỉ lệch → sberror 3; không phát bus; w1c xóa lỗi."""
    tb = await setup(dut)
    for access in (0, 1, 3, 4, 7):
        await tb.activate(readonaddr=1, access=access)
        await tb.wr(SBADDRESS0, 0x40)
        await tb.wr(SBDATA0, 0x55)
        st = await tb.wait_idle()
        assert sberror(st) == 4, f"access={access}: sberror={sberror(st)}"
        await tb.wr(SBCS, sbcs_word(clr_err=7))
        assert sberror(await tb.rd(SBCS)) == 0
    for off in (1, 2, 3):
        await tb.activate(readonaddr=0)
        await tb.wr(SBADDRESS0, 0x40 + off)
        await tb.wr(SBDATA0, 0x66)
        st = await tb.wait_idle()
        assert sberror(st) == 3, f"off={off}: sberror={sberror(st)}"
        await tb.wr(SBCS, sbcs_word(clr_err=7))
        await tb.wr(SBCS, sbcs_word(readonaddr=1))
        await tb.wr(SBADDRESS0, 0x80 + off)
        st = await tb.wait_idle()
        assert sberror(st) == 3
        await tb.wr(SBCS, sbcs_word(clr_err=7))
    assert tb.aw_count == tb.w_count == tb.ar_count == 0
    assert int.from_bytes(tb.ram.read(0x40, 4), "little") == 0
    tb.check()


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_da7_bus_errors(dut):
    """DA7: DECERR → 2, SLVERR → 7 cho đọc và ghi; lỗi dính chặn giao dịch mới; w1c từng bit; không tự tăng khi lỗi."""
    tb = await setup(dut)
    await tb.activate(readonaddr=1, autoinc=1)
    for resp, code in ((3, 2), (2, 7)):
        for write in (True, False):
            dut.inject_resp.value = resp
            await tb.wr(SBADDRESS0 if not write else SBADDRESS0, 0x500)
            if write:
                st0 = await tb.wait_idle()  # sbreadonaddr gây một lần đọc lỗi trước
                assert sberror(st0) == code
                await tb.wr(SBCS, sbcs_word(readonaddr=0, autoinc=1, clr_err=7))
                await tb.wr(SBDATA0, 0x77)
            st = await tb.wait_idle()
            assert sberror(st) == code, f"resp={resp} write={write}: {sberror(st)}"
            assert await tb.rd(SBADDRESS0) == 0x500, "địa chỉ tăng dù giao dịch lỗi"
            dut.inject_resp.value = 0
            # lỗi dính: giao dịch mới bị chặn
            aw, ar = tb.aw_count, tb.ar_count
            await tb.wr(SBDATA0, 0x88)
            await tb.wr(SBADDRESS0, 0x504)
            await tb.wait_idle()
            assert tb.aw_count == aw and tb.ar_count == ar, "giao dịch phát khi sberror ≠ 0"
            # w1c: ghi 0 không xóa, ghi đúng bit thì xóa
            await tb.wr(SBCS, sbcs_word(readonaddr=1, autoinc=1, clr_err=0))
            assert sberror(await tb.rd(SBCS)) == code
            await tb.wr(SBCS, sbcs_word(readonaddr=1, autoinc=1, clr_err=code))
            assert sberror(await tb.rd(SBCS)) == 0
    # sau khi xóa lỗi, bus chạy bình thường (tắt tự tăng: sbreadonaddr đã tăng địa chỉ sau lần đọc)
    await tb.wr(SBCS, sbcs_word(readonaddr=1))
    st = await tb.bus_write(0x600, 0x12345678)
    assert sberror(st) == 0 and int.from_bytes(tb.ram.read(0x600, 4), "little") == 0x12345678
    tb.check()


@cocotb.test(timeout_time=600, timeout_unit="us")
async def test_da8_busyerror(dut):
    """DA8: slave chậm: từng loại truy cập (ghi sbdata0, ghi sbaddress0, đọc sbdata0) khi sbbusy = 1 đặt
    sbbusyerror và bị bỏ qua; busyerror chặn giao dịch mới; w1c xóa."""
    tb = await setup(dut)
    await tb.activate(readonaddr=0)
    for i, kind in enumerate(("wr_data", "wr_addr", "rd_data")):
        base = 0x700 + 0x10 * i
        first = 0xAAAA0000 | i
        await tb.wr(SBADDRESS0, base)
        await tb.wr(SBCS, sbcs_word(readondata=1))
        tb.pause_all(lambda: itertools.repeat(True))
        await tb.wr(SBDATA0, first)
        st = await tb.rd(SBCS)
        assert st & SBBUSY and not st & SBBUSYERROR, f"{kind}: sbcs={st:#x}"
        if kind == "wr_data":
            await tb.wr(SBDATA0, 0xBBBB0000 | i)     # bị bỏ qua
        elif kind == "wr_addr":
            await tb.wr(SBADDRESS0, 0x900)           # bị bỏ qua
        else:
            assert await tb.rd(SBDATA0) == first     # trả dữ liệu, không phát đọc
        st = await tb.rd(SBCS)
        assert st & SBBUSYERROR and st & SBBUSY, f"{kind}: sbbusyerror chưa bật, sbcs={st:#x}"
        tb.pause_all(lambda: itertools.repeat(False))
        st = await tb.wait_idle()
        assert st & SBBUSYERROR and sberror(st) == 0
        assert int.from_bytes(tb.ram.read(base, 4), "little") == first, f"{kind}: ghi đầu bị hỏng"
        assert await tb.rd(SBADDRESS0) == base, f"{kind}: sbaddress0 bị đổi khi bận"
        assert await tb.rd(SBDATA0) == first, f"{kind}: sbdata0 bị đổi khi bận"
        # busyerror chặn giao dịch mới (kể cả sbreadondata)
        aw, ar = tb.aw_count, tb.ar_count
        await tb.wr(SBDATA0, 0xCCCC0000 | i)
        await tb.rd(SBDATA0)
        await tb.wait_idle()
        assert tb.aw_count == aw and tb.ar_count == ar, f"{kind}: giao dịch phát khi sbbusyerror = 1"
        await tb.wr(SBCS, sbcs_word(clr_busyerr=0))
        assert (await tb.rd(SBCS)) & SBBUSYERROR, "ghi 0 không được xóa sbbusyerror"
        await tb.wr(SBCS, sbcs_word(clr_busyerr=1))
        assert not (await tb.rd(SBCS)) & SBBUSYERROR
    await tb.wr(SBCS, sbcs_word())
    await tb.bus_write(0x780, 0xDDDD0004)
    assert int.from_bytes(tb.ram.read(0x780, 4), "little") == 0xDDDD0004
    tb.check()


@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_da9_ndmreset_pulse(dut):
    """DA9: ghi dmcontrol = 3 phát đúng một xung ndmreset 1 chu kỳ; đọc lại ndmreset = 0; dmactive = 0 không phát."""
    tb = await setup(dut)
    await tb.wr(DMCONTROL, 0x2)   # dmactive = 0: không phát
    await ClockCycles(dut.clk_i, 5)
    assert tb.ndm_pulses == []
    await tb.wr(DMCONTROL, 0x3)
    await ClockCycles(dut.clk_i, 10)
    assert len(tb.ndm_pulses) == 1, f"số chu kỳ ndmreset = {len(tb.ndm_pulses)}"
    assert await tb.rd(DMCONTROL) == 1
    await tb.wr(DMCONTROL, 0x1)
    await ClockCycles(dut.clk_i, 5)
    assert len(tb.ndm_pulses) == 1
    await tb.wr(DMCONTROL, 0x3)
    await ClockCycles(dut.clk_i, 5)
    assert len(tb.ndm_pulses) == 2 and tb.ndm_pulses[1] - tb.ndm_pulses[0] > 1
    tb.check()


@cocotb.test(timeout_time=300, timeout_unit="us")
async def test_da10_sys_reset_abort(dut):
    """DA10: rst_sys_ni hạ giữa giao dịch: hủy, sberror = 7, sbbusy về 0; cầu chạy lại sau khi xóa lỗi."""
    tb = await setup(dut)
    for write in (True, False):
        await tb.activate(readonaddr=int(not write))
        tb.pause_all(lambda: itertools.repeat(True))
        await tb.wr(SBADDRESS0, 0xA00)
        if write:
            await tb.wr(SBDATA0, 0x1111)
        assert (await tb.rd(SBCS)) & SBBUSY
        await RisingEdge(dut.clk_i)
        await Timer(1, unit="ns")
        dut.rst_sys_ni.value = 0
        await ClockCycles(dut.clk_i, 6)
        st = await tb.rd(SBCS)
        assert not st & SBBUSY and sberror(st) == 7, f"write={write}: sbcs={st:#x}"
        # RAM của testbench không có reset hệ thống: dựng lại kênh bằng reset nguồn của cocotbext-axi không cần;
        # chỉ nhả pause và rst_sys_ni
        tb.pause_all(lambda: itertools.repeat(False))
        await RisingEdge(dut.clk_i)
        await Timer(1, unit="ns")
        dut.rst_sys_ni.value = 1
        await tb.wr(SBCS, sbcs_word(clr_err=7))
        await tb.reset()  # đưa AxiRam về trạng thái sạch (giao dịch dở dang phía RAM)
        tb.violations = [v for v in tb.violations if "đổi khi chờ ready" not in v]
    await tb.activate(readonaddr=1)
    st = await tb.bus_write(0xA04, 0x2222)
    got, st = await tb.bus_read(0xA04)
    assert got == 0x2222 and sberror(st) == 0
    tb.check()


@cocotb.test(timeout_time=2000, timeout_unit="us")
async def test_da11_random_soak(dut):
    """DA11: chuỗi lệnh DMI ngẫu nhiên (cấu hình, địa chỉ lệch, lỗi bus, đọc/ghi) so với mô hình SbaModel."""
    tb = await setup(dut)
    tb.resp_ready_random = True
    tb.pause_all(lambda: itertools.cycle([random.random() < 0.3 for _ in range(37)]))
    m = SbaModel()
    await tb.wr(DMCONTROL, 1)
    m.write(DMCONTROL, 1)
    for i in range(400):
        r = random.random()
        resp = random.choice([0] * 8 + [2, 3])
        dut.inject_resp.value = resp
        if r < 0.12:
            v = sbcs_word(readonaddr=random.getrandbits(1), access=random.choice([2] * 6 + [0, 1, 3]),
                          autoinc=random.getrandbits(1), readondata=random.getrandbits(1),
                          clr_busyerr=random.getrandbits(1), clr_err=random.getrandbits(3))
            await tb.wr(SBCS, v)
            m.write(SBCS, v)
        elif r < 0.35:
            a = 4 * random.randrange(0, 0x400) + random.choice([0] * 9 + [1, 2, 3])
            await tb.wr(SBADDRESS0, a)
            m.write(SBADDRESS0, a, resp)
        elif r < 0.65:
            v = random.getrandbits(32)
            await tb.wr(SBDATA0, v)
            m.write(SBDATA0, v, resp)
        elif r < 0.9:
            got = await tb.rd(SBDATA0)
            exp = m.read(SBDATA0, resp)
            assert got == exp, f"bước {i}: sbdata0 {got:#x} != {exp:#x}"
        elif r < 0.97:
            got = await tb.rd(SBADDRESS0)
            assert got == m.addr, f"bước {i}: sbaddress0 {got:#x} != {m.addr:#x}"
        else:
            await tb.wr(DMCONTROL, 0)
            m.write(DMCONTROL, 0)
            await tb.wr(DMCONTROL, 1)
            m.write(DMCONTROL, 1)
        st = await tb.wait_idle()
        dut.inject_resp.value = 0
        assert st == m.sbcs(), f"bước {i}: sbcs {st:#x} != {m.sbcs():#x}"
    for a, v in m.mem.items():
        assert int.from_bytes(tb.ram.read(a, 4), "little") == v, f"RAM {a:#x}"
    tb.check()
