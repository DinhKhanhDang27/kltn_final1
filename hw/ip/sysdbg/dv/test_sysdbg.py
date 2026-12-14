"""Testbench cocotb cho sysdbg (top: DTM + dm_top của riscv-dbg) — nhóm TEST-SYSDBG2 (DM) và TEST-SYSDBG3 (SBA).

Chạy bằng dv/run_dm_adhoc.py (chưa nằm trong flow chuẩn vì manifest chưa có mã vendor, SPEC TBD-001).
Điều khiển từ phía debugger bằng mô hình quét JTAG (jtag_scan.py) -> DTM -> DMI -> dm_top thật.
  - Hart giả (HartModel) ở cổng bộ nhớ slave mô phỏng đúng hành vi vòng chờ của debug ROM (Debug Spec
    phụ lục A.2, "execution based"): vào debug mode khi debug_req_o lên (ghi HALTED), thăm dò cờ GO/RESUME
    tại base+0x400, trả lời GOING / RESUMING / HALTED. Địa chỉ cờ lấy từ dm_mem của upstream.
  - SBA: mô hình bộ nhớ byte (SbaMem) ở cổng master với độ trễ gnt/rvalid cấu hình được, lỗi bus theo vùng.
Mô hình kỳ vọng viết độc lập theo Debug Spec 0.13.2: dmstatus mục 3.12.2, dmcontrol 3.12.3, sbcs 3.12.18.
"""
import os
import random
import re
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

from jtag_scan import OP_NOP, OP_READ, OP_WRITE, ST_OK, ScanPort

REPO = Path(__file__).resolve().parents[4]
BASE = 0x1A11_0000
CLK_NS = 20
IDLE = 12
IDCODE = 0x15D17DB3

# Địa chỉ DMI (Debug Spec 3.12)
DATA0, DATA1, DMCONTROL, DMSTATUS, HARTINFO, ABSTRACTCS, COMMAND = 0x04, 0x05, 0x10, 0x11, 0x12, 0x16, 0x17
PROGBUF0, SBCS, SBADDRESS0, SBDATA0, HALTSUM0 = 0x20, 0x38, 0x39, 0x3C, 0x40
# Địa chỉ trong vùng debug (dm_mem)
A_HALTED, A_GOING, A_RESUMING, A_EXCEPTION, A_FLAGS, A_DATA0 = 0x100, 0x108, 0x110, 0x118, 0x400, 0x380


def dmstatus_fields(v):
    return {"version": v & 0xF, "authenticated": (v >> 7) & 1, "anyhalted": (v >> 8) & 1, "allhalted": (v >> 9) & 1,
            "anyrunning": (v >> 10) & 1, "allrunning": (v >> 11) & 1, "anyresumeack": (v >> 16) & 1,
            "allresumeack": (v >> 17) & 1, "anyhavereset": (v >> 18) & 1, "allhavereset": (v >> 19) & 1,
            "impebreak": (v >> 22) & 1}


class SlavePort:
    """Phía CPU của cổng slave: một giao dịch tại một thời điểm (khóa), req/gnt/rvalid."""

    def __init__(self, dut):
        self.dut = dut
        self.lock = cocotb.triggers.Lock()
        self.gnt_seen = []
        self.rvalid_delay = []

    async def access(self, we, addr, wdata=0, be=0xF):
        d = self.dut
        async with self.lock:
            await RisingEdge(d.clk_i)
            d.slv_req_i.value = 1
            d.slv_we_i.value = we
            d.slv_addr_i.value = addr
            d.slv_be_i.value = be
            d.slv_wdata_i.value = wdata
            await RisingEdge(d.clk_i)                 # DM lấy mẫu yêu cầu ở sườn này
            self.gnt_seen.append(int(d.slv_gnt_o.value))
            d.slv_req_i.value = 0
            await RisingEdge(d.clk_i)                 # giá trị trước sườn này = đầu ra sau sườn lấy mẫu
            rvalid = int(d.slv_rvalid_o.value)
            rdata = int(d.slv_rdata_o.value)
            assert rvalid == 1, "slv_rvalid_o phải lên đúng 1 chu kỳ sau yêu cầu"
            await RisingEdge(d.clk_i)
            assert int(d.slv_rvalid_o.value) == 0, "slv_rvalid_o chỉ là xung 1 chu kỳ"
        return rdata


class HartModel:
    """Hart tối thiểu: hành vi vòng chờ của debug ROM trên cổng slave."""

    def __init__(self, dut, slave):
        self.dut = dut
        self.slave = slave
        self.halted = False
        self.enabled = True
        self.resumes = 0
        self.gos = 0
        self.enter_count = 0
        self.exception_on_go = False

    async def run(self):
        d = self.dut
        while True:
            await ClockCycles(d.clk_i, 2)
            if not self.enabled:
                continue
            if int(d.ndmreset_o.value) == 1:
                self.halted = False
                continue
            if not self.halted:
                if int(d.debug_req_o.value) == 1:
                    self.enter_count += 1
                    await self.slave.access(1, BASE + A_HALTED, 0)          # "halted" (hart 0)
                    self.halted = True
                continue
            flags = await self.slave.access(0, BASE + A_FLAGS) & 0xFF
            if flags & 2:                                                    # RESUME
                await self.slave.access(1, BASE + A_RESUMING, 0)
                self.halted = False
                self.resumes += 1
            elif flags & 1:                                                  # GO: chạy lệnh trừu tượng
                self.gos += 1
                await self.slave.access(1, BASE + A_GOING, 0)
                if self.exception_on_go:
                    await self.slave.access(1, BASE + A_EXCEPTION, 0)
                await self.slave.access(1, BASE + A_HALTED, 0)               # xong, quay lại park loop


class SbaMem:
    """Bộ nhớ byte ở cổng SBA master, độ trễ gnt/rvalid cấu hình, vùng lỗi bus."""

    def __init__(self, dut):
        self.dut = dut
        self.mem = {}
        self.log = []                      # (we, addr, be, wdata) mỗi giao dịch đã chấp nhận
        self.gnt_delay = 0
        self.rvalid_delay = 0
        self.err_ranges = []               # [(lo, hi)) trả err = 1
        self.stall = False                 # True: không cấp gnt (để thử sbbusy)

    def word(self, addr):
        a = addr & ~3
        return sum(self.mem.get(a + i, 0) << (8 * i) for i in range(4))

    async def run(self):
        d = self.dut
        gnt = rv = 0
        rdata = err = 0
        wait_gnt = None
        resp = None
        d.sba_gnt_i.value = 0
        d.sba_rvalid_i.value = 0
        d.sba_rdata_i.value = 0
        d.sba_err_i.value = 0
        while True:
            await RisingEdge(d.clk_i)
            if int(d.rst_por_ni.value) == 0:
                gnt = rv = 0
                wait_gnt = resp = None
                d.sba_gnt_i.value = 0
                d.sba_rvalid_i.value = 0
                continue
            req = int(d.sba_req_o.value)
            if req and gnt:
                we, addr = int(d.sba_we_o.value), int(d.sba_addr_o.value)
                be, wdata = int(d.sba_be_o.value), int(d.sba_wdata_o.value)
                self.log.append((we, addr, be, wdata))
                bad = any(lo <= addr < hi for lo, hi in self.err_ranges)
                if we:
                    if not bad:
                        for i in range(4):
                            if (be >> i) & 1:
                                self.mem[(addr & ~3) + i] = (wdata >> (8 * i)) & 0xFF
                    rdata = 0
                else:
                    rdata = self.word(addr)
                err = int(bad)
                resp = self.rvalid_delay
                gnt = 0
                wait_gnt = None
            elif req and not gnt and resp is None and not self.stall:
                if wait_gnt is None:
                    wait_gnt = self.gnt_delay
                if wait_gnt == 0:
                    gnt = 1
                else:
                    wait_gnt -= 1
            rv = 0
            if resp is not None and not (req and gnt):
                if resp == 0:
                    rv = 1
                    resp = None
                else:
                    resp -= 1
            d.sba_gnt_i.value = gnt
            d.sba_rvalid_i.value = rv
            d.sba_rdata_i.value = rdata if rv else 0
            d.sba_err_i.value = err if rv else 0


class Tb:
    def __init__(self, dut, hart=True):
        self.dut = dut
        self.scan = ScanPort(dut, 7, 4 * CLK_NS)
        self.slave = SlavePort(dut)
        self.hart = HartModel(dut, self.slave)
        self.hart.enabled = hart
        self.sba = SbaMem(dut)

    async def start(self):
        d = self.dut
        d.rst_por_ni.value = 0
        d.rst_tck_ni.value = 0
        d.slv_req_i.value = 0
        d.slv_we_i.value = 0
        d.slv_addr_i.value = 0
        d.slv_be_i.value = 0
        d.slv_wdata_i.value = 0
        d.ndmreset_ack_i.value = 0
        self.scan.init_signals()
        cocotb.start_soon(Clock(d.clk_i, CLK_NS, unit="ns").start())
        await self.scan.start_clock()
        cocotb.start_soon(self.sba.run())
        cocotb.start_soon(self.hart.run())
        await ClockCycles(d.clk_i, 4)
        d.rst_por_ni.value = 1
        d.rst_tck_ni.value = 1
        await ClockCycles(d.clk_i, 4)

    # ------------------------------------------------------------------ debugger (qua JTAG -> DTM -> DMI)
    async def dmi_write(self, addr, data):
        cap = await self.scan.dmi(OP_WRITE, addr, data, IDLE)
        assert cap[2] == ST_OK, f"op={cap[2]} trước khi ghi DMI {addr:#x}"

    async def dmi_read(self, addr):
        await self.scan.dmi(OP_READ, addr, 0, IDLE)
        a, data, op = await self.scan.dmi(OP_NOP, 0, 0, IDLE)
        assert op == ST_OK and a == addr, (addr, a, op)
        return data

    async def wait_cycles(self, n):
        await ClockCycles(self.dut.clk_i, n)

    async def activate(self):
        await self.dmi_write(DMCONTROL, 1)                 # dmactive
        await self.wait_cycles(4)

    async def status(self):
        return dmstatus_fields(await self.dmi_read(DMSTATUS))

    async def wait_halted(self, want=1, timeout=400):
        for _ in range(timeout // 20):
            if (await self.status())["allhalted"] == want:
                return
            await self.wait_cycles(20)
        raise AssertionError("hart không đạt trạng thái halted=%d" % want)


def rom_words():
    """Đọc nội dung debug ROM (hai thanh ghi scratch) từ debug_rom.sv của upstream làm tham chiếu độc lập."""
    txt = (REPO / "hw/vendor/riscv_dbg/riscv_dbg/debug_rom/debug_rom.sv").read_text()
    body = txt[txt.index("assign mem = {"):txt.index("};")]
    ents = [int(a.replace("_", ""), 16) for a in re.findall(r"64'h([0-9a-fA-F_]+)", body)]
    ents.reverse()                                          # phần tử cuối trong dấu {} là mem[0]
    words = []
    for e in ents:
        words += [e & 0xFFFFFFFF, e >> 32]
    return words


# ------------------------------------------------------------------------------------------------ TEST-SYSDBG2
@cocotb.test()
async def test_idcode_dtmcs_through_top(dut):
    """TEST-SYSDBG2.1: DTM nối đúng vào top: IDCODE, DTMCS.abits = 7, dmactive/dmstatus sau reset (REQ-FUNC-009)."""
    tb = Tb(dut)
    await tb.start()
    assert await tb.scan.idcode() == IDCODE
    f = await tb.scan.dtmcs()
    assert f["abits"] == 7 and f["version"] == 1 and f["dmistat"] == 0
    assert int(dut.dmactive_o.value) == 0 and int(dut.debug_req_o.value) == 0 and int(dut.ndmreset_o.value) == 0
    await tb.activate()
    assert int(dut.dmactive_o.value) == 1
    st = await tb.status()
    assert st["version"] == 2 and st["authenticated"] == 1 and st["allrunning"] == 1 and st["anyrunning"] == 1
    assert st["allhalted"] == 0 and st["impebreak"] == 0
    # hartinfo: nscratch = 2, dataaccess = 1, datasize = DataCount = 2, dataaddr = 0x380
    assert await tb.dmi_read(HARTINFO) == (2 << 20) | (1 << 16) | (2 << 12) | 0x380
    assert (await tb.dmi_read(DMCONTROL)) & 1 == 1
    # dmactive = 0 đưa DM về trạng thái ban đầu
    await tb.dmi_write(DMCONTROL, 0)
    await tb.wait_cycles(4)
    assert int(dut.dmactive_o.value) == 0


@cocotb.test()
async def test_halt_resume(dut):
    """TEST-SYSDBG2.2: haltreq -> debug_req_o, hart báo halted, allhalted; resumereq -> resumeack (REQ-FUNC-010)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    for cycle in range(2):
        await tb.dmi_write(DMCONTROL, (1 << 31) | 1)                 # haltreq
        await tb.wait_cycles(4)
        assert int(dut.debug_req_o.value) == 1
        await tb.wait_halted(1)
        st = await tb.status()
        assert st["allhalted"] == 1 and st["anyhalted"] == 1 and st["allrunning"] == 0, st
        assert (await tb.dmi_read(HALTSUM0)) & 1 == 1
        assert tb.hart.halted
        await tb.dmi_write(DMCONTROL, 1)                             # bỏ haltreq
        await tb.wait_cycles(4)
        assert int(dut.debug_req_o.value) == 0
        assert tb.hart.halted                                        # vẫn halted cho tới khi resumereq
        n = tb.hart.resumes
        await tb.dmi_write(DMCONTROL, (1 << 30) | 1)                 # resumereq
        for _ in range(30):
            await tb.wait_cycles(10)
            st = await tb.status()
            if st["allresumeack"]:
                break
        assert st["allresumeack"] == 1 and st["anyresumeack"] == 1 and st["allrunning"] == 1, st
        assert st["allhalted"] == 0
        assert tb.hart.resumes == n + 1 and not tb.hart.halted
        assert int(dut.debug_req_o.value) == 0
        assert (await tb.dmi_read(HALTSUM0)) & 1 == 0
    assert tb.hart.enter_count == 2
    # haltreq ghi đọc lại bằng 0 (haltreq là W1 trong upstream)
    await tb.dmi_write(DMCONTROL, (1 << 31) | 1)
    assert (await tb.dmi_read(DMCONTROL)) >> 31 == 0


@cocotb.test()
async def test_ndmreset(dut):
    """TEST-SYSDBG2.3: ndmreset -> ndmreset_o, DM vẫn active; ack -> havereset, ackhavereset xóa (REQ-FUNC-011)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    # sau reset nguồn, havereset được đặt (Debug Spec 3.12.2); ackhavereset xóa nó
    assert (await tb.status())["anyhavereset"] == 1
    await tb.dmi_write(DMCONTROL, (1 << 28) | 1)
    await tb.wait_cycles(4)
    assert (await tb.status())["anyhavereset"] == 0
    await tb.dmi_write(DMCONTROL, (1 << 31) | 1)
    await tb.wait_halted(1)
    await tb.dmi_write(DMCONTROL, 1)
    assert int(dut.ndmreset_o.value) == 0
    await tb.dmi_write(DMCONTROL, 3)                                 # ndmreset | dmactive
    await tb.wait_cycles(4)
    assert int(dut.ndmreset_o.value) == 1
    assert int(dut.dmactive_o.value) == 1
    assert (await tb.dmi_read(DMCONTROL)) & 2 == 2
    st = await tb.status()
    assert st["allrunning"] == 1 and st["allhalted"] == 0           # hart bị reset: không còn halted
    await tb.dmi_write(DMCONTROL, 1)                                 # nhả ndmreset
    await tb.wait_cycles(4)
    assert int(dut.ndmreset_o.value) == 0
    assert (await tb.status())["anyhavereset"] == 0
    await FallingEdge(dut.clk_i)
    dut.ndmreset_ack_i.value = 1                                     # SYSCTRL báo reset xong (xung 1 chu kỳ)
    await FallingEdge(dut.clk_i)
    dut.ndmreset_ack_i.value = 0
    await tb.wait_cycles(4)
    st = await tb.status()
    assert st["anyhavereset"] == 1 and st["allhavereset"] == 1
    await tb.dmi_write(DMCONTROL, (1 << 28) | 1)                     # ackhavereset
    await tb.wait_cycles(4)
    assert (await tb.status())["anyhavereset"] == 0
    # DM và DTM vẫn dùng được sau ndmreset
    assert await tb.scan.idcode() == IDCODE
    await tb.dmi_write(DATA0, 0xA5A5A5A5)
    assert await tb.dmi_read(DATA0) == 0xA5A5A5A5


@cocotb.test()
async def test_abstract_and_data(dut):
    """TEST-SYSDBG2.4: data0/1, progbuf qua cổng slave, lệnh trừu tượng: GO/GOING/HALTED, cmderr (REQ-FUNC-012)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    # lệnh khi hart đang chạy: cmderr = 4 (halt/resume), xóa bằng ghi 1
    await tb.dmi_write(COMMAND, (2 << 20) | (1 << 17) | 0x1001)
    cs = await tb.dmi_read(ABSTRACTCS)
    assert (cs >> 8) & 7 == 4 and (cs >> 12) & 1 == 0, hex(cs)
    assert (cs & 0xF) == 2 and ((cs >> 24) & 0x1F) == 8               # datacount 2, progbufsize 8
    await tb.dmi_write(ABSTRACTCS, 7 << 8)
    assert (await tb.dmi_read(ABSTRACTCS) >> 8) & 7 == 0
    await tb.dmi_write(DMCONTROL, (1 << 31) | 1)
    await tb.wait_halted(1)
    await tb.dmi_write(DMCONTROL, 1)
    # data0/data1 hiện ra ở vùng dữ liệu debug (hart đọc bằng cổng slave) và ngược lại
    await tb.dmi_write(DATA0, 0x11223344)
    await tb.dmi_write(DATA1, 0x55667788)
    assert await tb.slave.access(0, BASE + A_DATA0) == 0x11223344
    assert await tb.slave.access(0, BASE + A_DATA0 + 4) == 0x55667788
    await tb.slave.access(1, BASE + A_DATA0, 0xCAFEBABE)
    assert await tb.dmi_read(DATA0) == 0xCAFEBABE
    # ghi byte lẻ bằng byte-enable
    await tb.slave.access(1, BASE + A_DATA0, 0x000000EE, be=0x1)
    assert await tb.dmi_read(DATA0) == 0xCAFEBAEE
    # progbuf0..1 (word 0 và 1 của buffer) hiện ở base + 0x360
    await tb.dmi_write(PROGBUF0, 0x00100073)
    await tb.dmi_write(PROGBUF0 + 1, 0x00000013)
    assert await tb.slave.access(0, BASE + 0x360) == 0x00100073
    assert await tb.slave.access(0, BASE + 0x364) == 0x00000013
    # lệnh Access Register hợp lệ: DM đặt cờ GO, hart GOING rồi HALTED, busy xuống, cmderr = 0
    g = tb.hart.gos
    await tb.dmi_write(COMMAND, (2 << 20) | (1 << 17) | 0x1001)      # aarsize=2, transfer, regno=x1 (đọc)
    for _ in range(20):
        await tb.wait_cycles(10)
        cs = await tb.dmi_read(ABSTRACTCS)
        if tb.hart.gos > g and not (cs >> 12) & 1:
            break
    assert tb.hart.gos == g + 1
    assert (cs >> 12) & 1 == 0 and (cs >> 8) & 7 == 0, hex(cs)
    # loại lệnh không hỗ trợ (quick access = 1): cmderr = 2
    await tb.dmi_write(COMMAND, (1 << 24))
    cs = await tb.dmi_read(ABSTRACTCS)
    assert (cs >> 8) & 7 == 2, hex(cs)
    await tb.dmi_write(ABSTRACTCS, 7 << 8)
    # hart báo exception khi chạy lệnh: cmderr = 3
    tb.hart.exception_on_go = True
    await tb.dmi_write(COMMAND, (2 << 20) | (1 << 17) | 0x1002)
    for _ in range(20):
        await tb.wait_cycles(10)
        cs = await tb.dmi_read(ABSTRACTCS)
        if not (cs >> 12) & 1:
            break
    assert (cs >> 8) & 7 == 3, hex(cs)


@cocotb.test()
async def test_slave_port_protocol(dut):
    """TEST-SYSDBG2.5: cổng slave: gnt = 1, rvalid đúng 1 chu kỳ sau req, debug ROM khớp upstream (REQ-FUNC-013)."""
    tb = Tb(dut, hart=False)
    await tb.start()
    await tb.activate()
    words = rom_words()
    assert len(words) == 40
    for i in (0, 1, 2, 3, 10, 11, 38, 39):
        got = await tb.slave.access(0, BASE + 0x800 + 4 * i)
        assert got == words[i], (i, hex(got), hex(words[i]))
    assert tb.slave.gnt_seen and all(tb.slave.gnt_seen)
    # vùng cờ: chưa có resume/go thì đọc 0
    assert await tb.slave.access(0, BASE + A_FLAGS) & 0xFF == 0
    # ghi HALTED làm halted trong dmstatus (hart 0); ghi RESUMING xóa nó
    await tb.slave.access(1, BASE + A_HALTED, 0)
    assert (await tb.status())["allhalted"] == 1
    await tb.slave.access(1, BASE + A_RESUMING, 0)
    assert (await tb.status())["allhalted"] == 0
    # hart không tồn tại (mã hart = 1) bị bỏ qua
    await tb.slave.access(1, BASE + A_HALTED, 1)
    assert (await tb.status())["allhalted"] == 0


# ------------------------------------------------------------------------------------------------ TEST-SYSDBG3
def sbcs_word(access=2, readonaddr=0, autoinc=0, readondata=0):
    return (1 << 29) | (readonaddr << 20) | (access << 17) | (autoinc << 16) | (readondata << 15)


async def sba_wait_idle(tb, timeout=60):
    for _ in range(timeout):
        v = await tb.dmi_read(SBCS)
        if not (v >> 21) & 1:
            return v
        await tb.wait_cycles(5)
    raise AssertionError("sbbusy không xuống")


@cocotb.test()
async def test_sba_basic(dut):
    """TEST-SYSDBG3.1: sbcs mặc định, ghi/đọc 32 bit, readonaddr (REQ-FUNC-014, 015)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    v = await tb.dmi_read(SBCS)
    assert (v >> 29) == 1                         # sbversion
    assert (v >> 5) & 0x7F == 32                  # sbasize
    assert (v >> 0) & 0x1F == 0b00111             # hỗ trợ 8/16/32, không có 64/128
    assert (v >> 12) & 7 == 0 and (v >> 21) & 3 == 0
    await tb.dmi_write(SBCS, sbcs_word(access=2))
    await tb.dmi_write(SBADDRESS0, 0x2000_0040)
    await tb.dmi_write(SBDATA0, 0xDEADBEEF)       # ghi sbdata0 -> ghi bus
    await sba_wait_idle(tb)
    assert tb.sba.log[-1] == (1, 0x2000_0040, 0xF, 0xDEADBEEF)
    assert tb.sba.word(0x2000_0040) == 0xDEADBEEF
    assert await tb.dmi_read(SBADDRESS0) == 0x2000_0040               # không tự tăng
    # đọc khi ghi địa chỉ (sbreadonaddr)
    tb.sba.mem.update({0x2000_0100 + i: b for i, b in enumerate([0x78, 0x56, 0x34, 0x12])})
    await tb.dmi_write(SBCS, sbcs_word(access=2, readonaddr=1))
    await tb.dmi_write(SBADDRESS0, 0x2000_0100)
    await sba_wait_idle(tb)
    assert tb.sba.log[-1][:3] == (0, 0x2000_0100, 0xF)
    assert await tb.dmi_read(SBDATA0) == 0x12345678
    assert (await tb.dmi_read(SBCS)) >> 12 & 7 == 0


@cocotb.test()
async def test_sba_sizes_autoinc(dut):
    """TEST-SYSDBG3.2: sbaccess 8/16/32, byte-enable và dịch lane, autoincrement, readondata (REQ-FUNC-015, 016)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    base = 0x2000_0200
    # ghi 8 bit vào từng lane
    await tb.dmi_write(SBCS, sbcs_word(access=0, autoinc=1))
    await tb.dmi_write(SBADDRESS0, base)
    for i, b in enumerate([0x11, 0x22, 0x33, 0x44]):
        await tb.dmi_write(SBDATA0, b)
        await sba_wait_idle(tb)
        we, addr, be, wdata = tb.sba.log[-1]
        assert (we, addr, be) == (1, base + i, 1 << i), (i, tb.sba.log[-1])
        assert (wdata >> (8 * i)) & 0xFF == b
    assert tb.sba.word(base) == 0x44332211
    assert await tb.dmi_read(SBADDRESS0) == base + 4                    # tự tăng 1 mỗi lần
    # ghi 16 bit hai lane
    await tb.dmi_write(SBCS, sbcs_word(access=1, autoinc=1))
    await tb.dmi_write(SBADDRESS0, base + 8)
    await tb.dmi_write(SBDATA0, 0xBEEF)
    await sba_wait_idle(tb)
    await tb.dmi_write(SBDATA0, 0xCAFE)
    await sba_wait_idle(tb)
    assert tb.sba.log[-2][1:3] == (base + 8, 0x3) and tb.sba.log[-1][1:3] == (base + 10, 0xC)
    assert tb.sba.word(base + 8) == 0xCAFEBEEF
    assert await tb.dmi_read(SBADDRESS0) == base + 12
    # đọc liên tiếp 32 bit bằng readonaddr + readondata + autoincrement
    vals = [0x01020304, 0xA0B0C0D0, 0x55AA55AA, 0xFFFFFFFF]
    for i, v in enumerate(vals):
        for j in range(4):
            tb.sba.mem[base + 0x20 + 4 * i + j] = (v >> (8 * j)) & 0xFF
    await tb.dmi_write(SBCS, sbcs_word(access=2, readonaddr=1, autoinc=1, readondata=1))
    await tb.dmi_write(SBADDRESS0, base + 0x20)
    await sba_wait_idle(tb)
    got = []
    for _ in vals:
        got.append(await tb.dmi_read(SBDATA0))      # mỗi lần đọc kích đọc kế tiếp
        await sba_wait_idle(tb)
    assert got == vals, [hex(x) for x in got]
    # đọc 8 bit ở lane lẻ: dm_sba dịch dữ liệu về LSB
    await tb.dmi_write(SBCS, sbcs_word(access=0, readonaddr=1))
    await tb.dmi_write(SBADDRESS0, base + 0x21)
    await sba_wait_idle(tb)
    assert tb.sba.log[-1][:3] == (0, base + 0x21, 0x2)
    assert await tb.dmi_read(SBDATA0) & 0xFF == (vals[0] >> 8) & 0xFF


@cocotb.test()
async def test_sba_errors(dut):
    """TEST-SYSDBG3.3: lỗi bus (2), lệch địa chỉ (3), cỡ không hỗ trợ (4), bận (sbbusyerror); lỗi chặn truy cập (REQ-FUNC-017)."""
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    tb.sba.err_ranges = [(0x3000_0000, 0x3000_1000)]
    # lỗi bus khi ghi
    await tb.dmi_write(SBCS, sbcs_word(access=2))
    await tb.dmi_write(SBADDRESS0, 0x3000_0010)
    await tb.dmi_write(SBDATA0, 0x1234)
    await tb.wait_cycles(30)
    v = await tb.dmi_read(SBCS)
    assert (v >> 12) & 7 == 2, hex(v)
    n = len(tb.sba.log)
    # lỗi dính: truy cập sau đó không được thực hiện cho tới khi xóa
    await tb.dmi_write(SBADDRESS0, 0x2000_0300)
    await tb.dmi_write(SBDATA0, 0xAAAA5555)
    await tb.wait_cycles(30)
    assert len(tb.sba.log) == n
    await tb.dmi_write(SBCS, sbcs_word(access=2) | (7 << 12))          # ghi 1 để xóa sberror
    assert (await tb.dmi_read(SBCS) >> 12) & 7 == 0
    await tb.dmi_write(SBDATA0, 0xAAAA5555)
    await sba_wait_idle(tb)
    assert tb.sba.word(0x2000_0300) == 0xAAAA5555
    # lỗi bus khi đọc
    await tb.dmi_write(SBCS, sbcs_word(access=2, readonaddr=1))
    await tb.dmi_write(SBADDRESS0, 0x3000_0020)
    await tb.wait_cycles(30)
    assert (await tb.dmi_read(SBCS) >> 12) & 7 == 2
    await tb.dmi_write(SBCS, (7 << 12) | sbcs_word(access=2))
    # lệch địa chỉ: 32 bit tại địa chỉ không chia hết 4
    await tb.dmi_write(SBADDRESS0, 0x2000_0302)
    await tb.dmi_write(SBDATA0, 1)
    await tb.wait_cycles(30)
    assert (await tb.dmi_read(SBCS) >> 12) & 7 == 3
    await tb.dmi_write(SBCS, sbcs_word(access=2) | (7 << 12))
    # cỡ không hỗ trợ (64 bit)
    await tb.dmi_write(SBCS, sbcs_word(access=3))
    await tb.dmi_write(SBADDRESS0, 0x2000_0400)
    await tb.dmi_write(SBDATA0, 1)
    await tb.wait_cycles(30)
    assert (await tb.dmi_read(SBCS) >> 12) & 7 == 4
    await tb.dmi_write(SBCS, sbcs_word(access=2) | (7 << 12))
    # bận: bus không cấp gnt, ghi sbdata0 lần hai -> sbbusyerror (bit 22), DMI trả "bận"
    tb.sba.stall = True
    await tb.dmi_write(SBCS, sbcs_word(access=2))
    await tb.dmi_write(SBADDRESS0, 0x2000_0500)
    await tb.dmi_write(SBDATA0, 0x77)
    await tb.wait_cycles(10)
    v = await tb.dmi_read(SBCS)
    assert (v >> 21) & 1 == 1 and (v >> 22) & 1 == 0, hex(v)           # đang bận, chưa lỗi
    cap = await tb.scan.dmi(OP_WRITE, SBDATA0, 0x88, IDLE)             # ghi lúc đang bận
    cap = await tb.scan.dmi(OP_NOP, 0, 0, IDLE)
    assert cap[2] == 3, cap                                           # DM trả DTM_BUSY -> DTM báo bận dính
    await tb.scan.dtmcs(write=1 << 16)                                  # dmireset
    tb.sba.stall = False
    await sba_wait_idle(tb)
    v = await tb.dmi_read(SBCS)
    assert (v >> 22) & 1 == 1, hex(v)                                  # sbbusyerror
    assert tb.sba.word(0x2000_0500) == 0x77                             # lệnh đầu vẫn hoàn tất, lệnh sau bị bỏ
    await tb.dmi_write(SBCS, sbcs_word(access=2) | (1 << 22))          # ghi 1 xóa sbbusyerror
    assert (await tb.dmi_read(SBCS) >> 22) & 1 == 0


@cocotb.test()
async def test_sba_random(dut):
    """TEST-SYSDBG3.4: truy cập ngẫu nhiên mọi cỡ, độ trễ gnt/rvalid ngẫu nhiên, đối chiếu bộ nhớ mô hình (REQ-FUNC-014..016)."""
    rnd = random.Random(int(os.environ.get("SYSDBG_SEED", "3")))
    tb = Tb(dut)
    await tb.start()
    await tb.activate()
    ref = {}
    for it in range(60):
        tb.sba.gnt_delay = rnd.randrange(0, 4)
        tb.sba.rvalid_delay = rnd.randrange(0, 4)
        size = rnd.choice([0, 1, 2])
        addr = 0x2000_1000 + (rnd.randrange(0, 64) << size)
        if rnd.random() < 0.5:
            data = rnd.getrandbits(8 << size)
            await tb.dmi_write(SBCS, sbcs_word(access=size))
            await tb.dmi_write(SBADDRESS0, addr)
            await tb.dmi_write(SBDATA0, data)
            await sba_wait_idle(tb)
            for i in range(1 << size):
                ref[addr + i] = (data >> (8 * i)) & 0xFF
        else:
            await tb.dmi_write(SBCS, sbcs_word(access=size, readonaddr=1))
            await tb.dmi_write(SBADDRESS0, addr)
            await sba_wait_idle(tb)
            got = await tb.dmi_read(SBDATA0)
            exp = sum(ref.get(addr + i, 0) << (8 * i) for i in range(1 << size))
            assert got & ((1 << (8 << size)) - 1) == exp, (it, hex(addr), size, hex(got), hex(exp))
        assert (await tb.dmi_read(SBCS) >> 12) & 7 == 0
    for a, b in ref.items():
        assert tb.sba.mem.get(a, 0) == b
