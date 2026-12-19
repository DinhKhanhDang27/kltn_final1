"""Testbench cocotb cho sysdbg_dtm (BLK-SYSDBG-001) — nhóm TEST-SYSDBG1 (DTM).

Mô hình tham chiếu viết độc lập với RTL, theo RISC-V External Debug Support 0.13.2 mục 6.1:
  - IDCODE (bit 0 = 1), DTMCS (version 1, abits, idle, dmistat, dmireset, dmihardreset), DMI (op/data/address)
  - op đọc ra: 0 hoàn tất, 2 lỗi dính, 3 bận dính; xóa bằng dmireset; BYPASS cho IR không dùng
  - "In Update-DR, the DTM starts the operation unless the current status reported in op is sticky"
Phía Debug Module là mô hình DmMock (độ trễ, giữ phản hồi, địa chỉ lỗi) đối chiếu bằng danh sách yêu cầu đã nhận.
Tham số (AbitsWidth) lấy từ biến môi trường PARAM_* do simflow xuất.
"""
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge

from jtag_scan import (DTMCS_DMIHARDRESET, DTMCS_DMIRESET, IR_BYPASS, OP_NOP, OP_READ, OP_WRITE, ST_BUSY,
                       ST_FAILED, ST_OK, ScanPort)

ABITS = int(os.environ.get("PARAM_AbitsWidth", "7"))
IDCODE = 0x15D17DB3
IDLE = 8                  # chu kỳ TCK nghỉ sau mỗi lần quét: đủ cho DM xong việc (tck chậm hơn clk_i)
CLK_NS = 20


def dm_default(addr):
    """Giá trị đọc mặc định của DM giả ở địa chỉ chưa ghi."""
    return (0xC0DE0000 ^ (addr * 0x01010101)) & 0xFFFFFFFF


class DmMock:
    """Debug Module giả ở miền clk_i: nhận yêu cầu DMI, trả phản hồi sau `latency` chu kỳ."""

    def __init__(self, dut):
        self.dut = dut
        self.mem = {}
        self.reqs = []                 # (op, addr, data) đã nhận (bắt tay yêu cầu hoàn tất)
        self.err_addrs = set()         # địa chỉ trả resp = 2
        self.busy_addrs = set()        # địa chỉ trả resp = 3
        self.latency = 1
        self.hold = False              # True: không trả phản hồi
        self.rst_low_cycles = 0        # số chu kỳ dmi_rst_no = 0
        self.rst_pulses = 0            # số xung (cạnh xuống) của dmi_rst_no
        self._prev_rst = 1
        self.pending = None
        self.resp_valid = False
        self.resp = (0, 0)

    def flush(self):
        self.pending = None
        self.resp_valid = False

    async def run(self):
        d = self.dut
        d.dmi_req_ready_i.value = 1
        d.dmi_resp_valid_i.value = 0
        d.dmi_resp_data_i.value = 0
        d.dmi_resp_resp_i.value = 0
        ready = True
        while True:
            await RisingEdge(d.clk_i)
            if int(d.rst_ni.value) == 0:
                self.flush()
                ready = True
                d.dmi_req_ready_i.value = 1
                d.dmi_resp_valid_i.value = 0
                continue
            rst_n = int(d.dmi_rst_no.value)
            if rst_n == 0:
                self.rst_low_cycles += 1
                if self._prev_rst == 1:
                    self.rst_pulses += 1
                self.flush()           # xóa đồng bộ FIFO phản hồi của DM
                ready = True
            self._prev_rst = rst_n
            valid = int(d.dmi_req_valid_o.value) == 1
            if self.resp_valid and int(d.dmi_resp_ready_o.value) == 1:
                self.resp_valid = False
                ready = True
            elif valid and ready and rst_n == 1:
                op = int(d.dmi_req_op_o.value)
                addr = int(d.dmi_req_addr_o.value)
                data = int(d.dmi_req_data_o.value)
                self.reqs.append((op, addr, data))
                self.pending = [self.latency, op, addr, data]
                ready = False
            if self.pending is not None and not self.hold:
                if self.pending[0] > 0:
                    self.pending[0] -= 1
                if self.pending[0] == 0 and not self.resp_valid:
                    _, op, addr, data = self.pending
                    self.pending = None
                    if addr in self.err_addrs:
                        self.resp = (0, 2)
                    elif addr in self.busy_addrs:
                        self.resp = (0, 3)
                    elif op == OP_WRITE:
                        self.mem[addr] = data
                        self.resp = (0, 0)
                    else:
                        self.resp = (self.mem.get(addr, dm_default(addr)), 0)
                    self.resp_valid = True
            d.dmi_req_ready_i.value = 1 if ready else 0
            d.dmi_resp_valid_i.value = 1 if self.resp_valid else 0
            d.dmi_resp_data_i.value = self.resp[0] if self.resp_valid else 0
            d.dmi_resp_resp_i.value = self.resp[1] if self.resp_valid else 0


class Tb:
    def __init__(self, dut, tck_ns=4 * CLK_NS, phase_ns=0):
        self.dut = dut
        self.scan = ScanPort(dut, ABITS, tck_ns, phase_ns)
        self.dm = DmMock(dut)
        self.started = False

    async def start(self):
        d = self.dut
        d.rst_ni.value = 0
        d.rst_tck_ni.value = 0
        self.scan.init_signals()
        cocotb.start_soon(Clock(d.clk_i, CLK_NS, unit="ns").start())
        await self.scan.start_clock()
        cocotb.start_soon(self.dm.run())
        await ClockCycles(d.clk_i, 4)
        d.rst_ni.value = 1
        d.rst_tck_ni.value = 1
        await ClockCycles(d.clk_i, 4)

    async def wait_dm(self, cycles=40):
        await ClockCycles(self.dut.clk_i, cycles)

    async def dmi(self, op, addr=0, data=0, idle=IDLE):
        return await self.scan.dmi(op, addr, data, idle)

    async def write(self, addr, data, idle=IDLE):
        return await self.dmi(OP_WRITE, addr, data, idle)

    async def read_result(self, addr, idle=IDLE):
        """Đọc DMI hai bước: phát lệnh đọc, rồi quét nop để lấy (address, data, op) của lệnh đọc."""
        await self.dmi(OP_READ, addr, 0, idle)
        return await self.dmi(OP_NOP, 0, 0, idle)


@cocotb.test()
async def test_idcode_dtmcs_bypass(dut):
    """TEST-SYSDBG1.1: IDCODE, DTMCS và BYPASS đúng Debug Spec 6.1.2-6.1.4, 6.1.6 (REQ-FUNC-001, 002, 003)."""
    tb = Tb(dut)
    await tb.start()
    sc = tb.scan
    for _ in range(3):                                   # nạp lại mỗi lần Capture-DR
        assert await sc.idcode(idle=2) == IDCODE
    assert IDCODE & 1 == 1
    for _ in range(2):
        f = await sc.dtmcs(idle=2)
        assert f["version"] == 1, f
        assert f["abits"] == ABITS, f
        assert f["idle"] == 1, f
        assert f["dmistat"] == 0, f
        assert f["upper"] == 0 and f["bit15"] == 0 and f["dmireset"] == 0 and f["dmihardreset"] == 0, f
    # BYPASS: 0x1f và mọi IR chưa hiện thực (kể cả 0x00) chọn thanh ghi 1 bit: TDO = TDI trễ một nhịp
    rnd = random.Random(7)
    for ir in [IR_BYPASS, 0x00, 0x02, 0x0F, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x1E]:
        pat = rnd.getrandbits(40)
        out = await sc.dr_scan(ir, pat, 40)
        assert out == (pat << 1) & ((1 << 40) - 1), f"ir={ir:#x}: out={out:#x} pat={pat:#x}"
    # quét IDCODE với dữ liệu rác không làm đổi gì
    assert await sc.dr_scan(0x01, 0xFFFFFFFF, 32) == IDCODE
    assert await sc.idcode() == IDCODE
    # DTMCS ghi các bit khác dmireset/dmihardreset không có tác dụng phụ
    await sc.dtmcs(write=0x0000_FFFF)
    f = await sc.dtmcs()
    assert f["version"] == 1 and f["abits"] == ABITS and f["dmistat"] == 0
    assert tb.dm.reqs == []


@cocotb.test()
async def test_dmi_write_read(dut):
    """TEST-SYSDBG1.2: đọc/ghi DMI: địa chỉ, dữ liệu, op đúng và DM nhận đúng yêu cầu (REQ-FUNC-004, 005)."""
    tb = Tb(dut)
    await tb.start()
    amax = (1 << ABITS) - 1
    cases = [(0, 0), (amax, 0xFFFFFFFF), (1, 0x80000000), (amax - 1, 0x00000001), (0x10 & amax, 0xA5A5A5A5),
             (0x11 & amax, 0x5A5A5A5A), (amax // 2, 0xDEADBEEF)]
    exp = []
    for a, v in cases:
        cap = await tb.write(a, v)
        assert cap[2] == ST_OK, cap
        exp.append((OP_WRITE, a, v))
    assert tb.dm.reqs == exp
    # sau lệnh ghi, quét tiếp trả địa chỉ của lệnh ghi với op = 0
    cap = await tb.dmi(OP_NOP)
    assert cap[0] == cases[-1][0] and cap[2] == ST_OK
    assert tb.dm.reqs == exp                              # nop không gửi gì
    for a, v in cases:
        addr, data, op = await tb.read_result(a)
        assert (addr, data, op) == (a, v, ST_OK), (a, v, addr, data, op)
    exp += [(OP_READ, a, 0) for a, _ in cases]
    assert [r[:2] for r in tb.dm.reqs] == [r[:2] for r in exp]
    # đọc địa chỉ chưa ghi
    addr, data, op = await tb.read_result(5)
    assert (addr, data, op) == (5, dm_default(5), ST_OK)
    f = await tb.scan.dtmcs()
    assert f["dmistat"] == 0


@cocotb.test()
async def test_dmi_nop_and_reserved(dut):
    """TEST-SYSDBG1.3: op nop và op 3 (dành riêng) không gửi gì lên DM và không tạo lỗi (REQ-FUNC-005)."""
    tb = Tb(dut)
    await tb.start()
    await tb.write(3, 0x1234)
    n = len(tb.dm.reqs)
    for _ in range(4):
        cap = await tb.dmi(OP_NOP, 7, 0xFFFFFFFF)
        assert cap[2] == ST_OK
    for _ in range(3):
        cap = await tb.dmi(3, 9, 0xFFFFFFFF)
        assert cap[2] == ST_OK
    assert len(tb.dm.reqs) == n
    assert (await tb.scan.dtmcs())["dmistat"] == 0
    # nop khi giao dịch đang bay không được báo bận
    tb.dm.hold = True
    await tb.dmi(OP_WRITE, 4, 0x77, idle=0)
    cap = await tb.dmi(OP_NOP, 0, 0, idle=0)
    assert cap[2] == ST_OK
    cap = await tb.dmi(OP_NOP, 0, 0, idle=0)
    assert cap[2] == ST_OK
    tb.dm.hold = False
    await tb.wait_dm()
    assert (await tb.dmi(OP_NOP))[2] == ST_OK
    assert tb.dm.mem[4] == 0x77


@cocotb.test()
async def test_busy_sticky_read(dut):
    """TEST-SYSDBG1.4: Capture-DR khi lệnh đọc chưa xong trả op = 3 dính; dmireset cho phép lấy kết quả (REQ-FUNC-006)."""
    tb = Tb(dut)
    await tb.start()
    tb.dm.mem[0x21 & ((1 << ABITS) - 1)] = 0xCAFE0001
    a = 0x21 & ((1 << ABITS) - 1)
    tb.dm.hold = True
    await tb.dmi(OP_READ, a, 0, idle=0)
    cap = await tb.dmi(OP_NOP, 0, 0, idle=0)                  # lệnh đọc còn bay: chưa có dữ liệu
    assert cap[2] == ST_BUSY, cap
    tb.dm.hold = False
    await tb.wait_dm()
    n = len(tb.dm.reqs)
    cap = await tb.dmi(OP_WRITE, 2, 0x99)                     # dính: lệnh mới bị bỏ qua
    assert cap[2] == ST_BUSY
    cap = await tb.dmi(OP_READ, 3, 0)
    assert cap[2] == ST_BUSY
    assert len(tb.dm.reqs) == n
    assert (await tb.scan.dtmcs())["dmistat"] == ST_BUSY
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    assert (await tb.scan.dtmcs())["dmistat"] == ST_OK
    cap = await tb.dmi(OP_NOP)                                # hoàn tất giao dịch trước: có dữ liệu
    assert cap == (a, 0xCAFE0001, ST_OK), cap
    cap = await tb.write(2, 0x99)                             # chạy lại bình thường
    assert cap[2] == ST_OK
    assert tb.dm.mem[2] == 0x99


@cocotb.test()
async def test_busy_sticky_update(dut):
    """TEST-SYSDBG1.5: Update-DR khi còn giao dịch đang bay: bỏ qua lệnh mới, op = 3 dính (REQ-FUNC-006)."""
    tb = Tb(dut)
    await tb.start()
    tb.dm.hold = True
    await tb.dmi(OP_WRITE, 8, 0x11, idle=0)
    cap = await tb.dmi(OP_WRITE, 9, 0x22, idle=0)             # Capture lúc này còn op=0 (lệnh ghi)
    assert cap[2] == ST_OK
    cap = await tb.dmi(OP_NOP, 0, 0, idle=0)
    assert cap[2] == ST_BUSY                                  # lệnh thứ hai đã gây bận
    tb.dm.hold = False
    await tb.wait_dm()
    assert tb.dm.reqs == [(OP_WRITE, 8, 0x11)]                # chỉ lệnh đầu tới DM
    assert 9 not in tb.dm.mem
    assert (await tb.scan.dtmcs())["dmistat"] == ST_BUSY
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    cap = await tb.write(9, 0x22)
    assert cap[2] == ST_OK
    assert tb.dm.mem[9] == 0x22 and tb.dm.mem[8] == 0x11


@cocotb.test()
async def test_op_failed_sticky(dut):
    """TEST-SYSDBG1.6: DM trả lỗi -> op = 2 dính, dmistat = 2; lệnh sau bị bỏ qua tới dmireset (REQ-FUNC-006)."""
    tb = Tb(dut)
    await tb.start()
    bad, good = 6, 12 & ((1 << ABITS) - 1)
    tb.dm.err_addrs.add(bad)
    await tb.write(bad, 0x1)
    cap = await tb.dmi(OP_NOP)
    assert cap[2] == ST_FAILED, cap
    assert (await tb.scan.dtmcs())["dmistat"] == ST_FAILED
    n = len(tb.dm.reqs)
    cap = await tb.write(good, 0x42)                          # bị bỏ qua
    assert cap[2] == ST_FAILED
    cap = await tb.dmi(OP_READ, good, 0)
    assert cap[2] == ST_FAILED
    assert len(tb.dm.reqs) == n and good not in tb.dm.mem
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    assert (await tb.scan.dtmcs())["dmistat"] == ST_OK
    assert (await tb.write(good, 0x42))[2] == ST_OK
    assert tb.dm.mem[good] == 0x42
    # lỗi khi đọc
    addr, data, op = await tb.read_result(bad)
    assert op == ST_FAILED
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    addr, data, op = await tb.read_result(good)
    assert (addr, data, op) == (good, 0x42, ST_OK)
    # DM trả "bận" (resp = 3) cũng thành trạng thái dính 3
    tb.dm.busy_addrs.add(7)
    await tb.write(7, 5)
    assert (await tb.dmi(OP_NOP))[2] == ST_BUSY
    assert (await tb.scan.dtmcs())["dmistat"] == ST_BUSY
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    # lỗi đầu tiên được giữ: dmistat không bị "bận" ghi đè
    tb.dm.hold = True
    tb.dm.busy_addrs.clear()
    tb.dm.err_addrs.add(bad)
    await tb.write(bad, 1, idle=0)
    tb.dm.hold = False
    await tb.wait_dm()
    assert (await tb.dmi(OP_NOP, idle=0))[2] == ST_FAILED
    assert (await tb.dmi(OP_WRITE, 1, 1, idle=0))[2] == ST_FAILED
    assert (await tb.scan.dtmcs())["dmistat"] == ST_FAILED


@cocotb.test()
async def test_dmihardreset(dut):
    """TEST-SYSDBG1.7: dmihardreset hủy giao dịch, xóa lỗi dính và phát đúng một xung dmi_rst_no (REQ-FUNC-007)."""
    tb = Tb(dut)
    await tb.start()
    # (a) giao dịch đang bay không bao giờ xong
    tb.dm.hold = True
    await tb.dmi(OP_READ, 5, 0, idle=0)
    await tb.scan.dtmcs(write=DTMCS_DMIHARDRESET, idle=IDLE)
    assert tb.dm.rst_pulses == 1 and tb.dm.rst_low_cycles == 1, (tb.dm.rst_pulses, tb.dm.rst_low_cycles)
    tb.dm.hold = False
    cap = await tb.dmi(OP_NOP)
    assert cap[2] == ST_OK
    assert (await tb.scan.dtmcs())["dmistat"] == ST_OK
    cap = await tb.write(5, 0xABCD1234)
    assert cap[2] == ST_OK
    assert await tb.read_result(5) == (5, 0xABCD1234, ST_OK)
    # (b) xóa luôn lỗi dính (không cần dmireset)
    tb.dm.err_addrs.add(9)
    await tb.write(9, 1)
    assert (await tb.dmi(OP_NOP))[2] == ST_FAILED
    await tb.scan.dtmcs(write=DTMCS_DMIHARDRESET)
    await tb.wait_dm()
    assert tb.dm.rst_pulses == 2 and tb.dm.rst_low_cycles == 2
    assert (await tb.scan.dtmcs())["dmistat"] == ST_OK
    assert (await tb.dmi(OP_NOP))[2] == ST_OK
    tb.dm.err_addrs.clear()
    assert (await tb.write(10, 2))[2] == ST_OK
    # (c) hardreset lúc rảnh
    await tb.scan.dtmcs(write=DTMCS_DMIHARDRESET)
    await tb.wait_dm()
    assert tb.dm.rst_pulses == 3 and tb.dm.rst_low_cycles == 3
    assert await tb.read_result(10) == (10, 2, ST_OK)
    # (d) dmihardreset và dmireset cùng lúc: hardreset thắng; chỉ dmireset thì không có xung
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    await tb.wait_dm()
    assert tb.dm.rst_pulses == 3
    await tb.scan.dtmcs(write=DTMCS_DMIRESET | DTMCS_DMIHARDRESET)
    await tb.wait_dm()
    assert tb.dm.rst_pulses == 4


@cocotb.test()
async def test_hardreset_race_response(dut):
    """TEST-SYSDBG1.8: phản hồi của DM đến sát lúc hủy không làm lệch bắt tay (REQ-FUNC-007)."""
    tb = Tb(dut)
    await tb.start()
    d = dut
    for k in range(0, 8):
        tb.dm.hold = True
        await tb.dmi(OP_READ, 3, 0, idle=0)
        await ClockCycles(d.clk_i, 8)                     # yêu cầu đã tới DM và đang chờ

        async def release(k=k):
            await tb.scan.update_event.wait()
            await ClockCycles(d.clk_i, k)
            tb.dm.hold = False

        rel = cocotb.start_soon(release())
        await tb.scan.dtmcs(write=DTMCS_DMIHARDRESET, idle=IDLE)
        await rel
        await tb.wait_dm()
        assert (await tb.dmi(OP_NOP))[2] == ST_OK, k
        v = 0x1000 + k
        assert (await tb.write(3, v))[2] == ST_OK, k
        addr, data, op = await tb.read_result(3)
        assert (addr, data, op) == (3, v, ST_OK), (k, addr, data, op)
        assert (await tb.scan.dtmcs())["dmistat"] == ST_OK


@cocotb.test()
async def test_reset_midflight(dut):
    """TEST-SYSDBG1.9: reset nguồn giữa giao dịch đưa DTM về trạng thái sạch (REQ-FUNC-008)."""
    tb = Tb(dut)
    await tb.start()
    d = dut
    tb.dm.err_addrs.add(1)
    await tb.write(1, 1)
    assert (await tb.dmi(OP_NOP))[2] == ST_FAILED
    tb.dm.hold = True
    tb.dm.err_addrs.clear()
    await tb.scan.dtmcs(write=DTMCS_DMIRESET)
    await tb.dmi(OP_READ, 4, 0, idle=0)
    d.rst_ni.value = 0
    d.rst_tck_ni.value = 0
    await ClockCycles(d.clk_i, 4)
    d.rst_ni.value = 1
    d.rst_tck_ni.value = 1
    tb.dm.hold = False
    await ClockCycles(d.clk_i, 4)
    assert await tb.scan.idcode() == IDCODE
    assert (await tb.scan.dtmcs())["dmistat"] == ST_OK
    cap = await tb.dmi(OP_NOP)
    assert cap == (0, 0, ST_OK), cap
    assert (await tb.write(4, 0x44))[2] == ST_OK
    assert await tb.read_result(4) == (4, 0x44, ST_OK)


@cocotb.test()
async def test_random_mix(dut):
    """TEST-SYSDBG1.10: chuỗi quét ngẫu nhiên (độ trễ DM, lỗi chèn, dmireset) khớp mô hình giao dịch (REQ-FUNC-004..007)."""
    rnd = random.Random(int(os.environ.get("SYSDBG_SEED", "1")))
    amask = (1 << ABITS) - 1
    tb = Tb(dut)
    await tb.start()
    mem = {}
    err_addrs = {rnd.randrange(0, amask + 1) for _ in range(3)}
    tb.dm.err_addrs = set(err_addrs)
    model = {"err": 0, "last_op": None, "addr": 0, "data": 0}
    hist = []
    for i in range(300):
        tb.dm.latency = rnd.randrange(0, 6)
        if rnd.random() < 0.08:
            wr = DTMCS_DMIRESET if rnd.random() < 0.5 else 0
            f = await tb.scan.dtmcs(write=wr, idle=IDLE)
            assert f["dmistat"] == model["err"], (i, f, model)
            if wr:
                model["err"] = 0
            continue
        op = rnd.choice([OP_NOP, OP_READ, OP_READ, OP_WRITE, OP_WRITE, 3])
        addr = rnd.randrange(0, amask + 1)
        if rnd.random() < 0.2:
            addr = rnd.choice(sorted(err_addrs))
        data = rnd.getrandbits(32)
        ca, cd, cop = await tb.dmi(op, addr, data, idle=IDLE)
        hist = (hist + [(i, op, addr, hex(data), tb.dm.latency, (ca, hex(cd), cop))])[-4:]
        assert cop == model["err"], (i, cop, model, hist)
        if model["err"] == 0 and model["last_op"] is not None:
            assert ca == model["addr"], (i, ca, model)
            if model["last_op"] == OP_READ and model["data"] is not None:   # dữ liệu sau lệnh lỗi là không xác định
                assert cd == model["data"], (i, hex(cd), model, hist)
        if op in (OP_READ, OP_WRITE) and model["err"] == 0:
            model["last_op"], model["addr"] = op, addr
            if addr in err_addrs:
                model["err"] = 2
                model["data"] = None
            elif op == OP_WRITE:
                mem[addr] = data
                model["data"] = data
            else:
                model["data"] = mem.get(addr, dm_default(addr))
    # DM thấy đúng chuỗi lệnh hợp lệ: ghi vào bộ nhớ DM giả khớp mô hình
    for a, v in mem.items():
        assert tb.dm.mem.get(a) == v, (a, v)


@cocotb.test()
async def test_tck_ratio(dut):
    """TEST-SYSDBG1.11: đúng với nhiều tỉ lệ chu kỳ TCK / clk_i và pha lệch (CDC hai pha, REQ-NFR-001)."""
    tb = Tb(dut, tck_ns=2 * CLK_NS)
    await tb.start()
    rnd = random.Random(11)
    mem = {}
    amask = (1 << ABITS) - 1
    for k, (tck_ns, phase) in enumerate([(2 * CLK_NS, 0), (3 * CLK_NS + 4, 7), (5 * CLK_NS, 13), (7 * CLK_NS + 2, 3),
                                         (11 * CLK_NS, 9), (2 * CLK_NS + 2, 1), (4 * CLK_NS, 0)]):
        tb.scan.set_period(tck_ns, phase)
        idle = max(IDLE, 40 * CLK_NS // tck_ns + 3)
        for _ in range(30):
            tb.dm.latency = rnd.randrange(0, 5)
            a = rnd.randrange(0, amask + 1)
            if rnd.random() < 0.5:
                v = rnd.getrandbits(32)
                assert (await tb.write(a, v, idle=idle))[2] == ST_OK
                mem[a] = v
            else:
                addr, data, op = await tb.read_result(a, idle=idle)
                assert (addr, op) == (a, ST_OK), (k, addr, op)
                assert data == mem.get(a, dm_default(a)), (k, hex(data), a)
        assert (await tb.scan.dtmcs(idle=idle))["dmistat"] == ST_OK
