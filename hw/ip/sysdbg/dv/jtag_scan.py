"""Mô hình quét JTAG di động cho testbench sysdbg (BLK-SYSDBG-001, Debug Spec 0.13.2 mục 6.1).

Đóng vai bộ quét (sld_virtual_jtag hoặc TAP đã giải mã): đặt `ir_i`, phát xung capture 1 chu kỳ TCK, giữ
`shift_i` đúng L chu kỳ (LSB ra trước, bit TDO lấy ở sườn xuống trước sườn lên dịch), phát xung update 1 chu kỳ,
rồi thêm các chu kỳ Run-Test/Idle. Mọi tín hiệu điều khiển đổi ở sườn xuống của TCK.

Hàm tiện ích mã hóa/giải mã DTMCS và DMI theo bảng trong Debug Spec 6.1.4 và 6.1.5 (viết độc lập với RTL).
"""
import cocotb
from cocotb.triggers import FallingEdge, RisingEdge, Timer

IR_BYPASS, IR_IDCODE, IR_DTMCS, IR_DMI = 0x1F, 0x01, 0x10, 0x11
OP_NOP, OP_READ, OP_WRITE = 0, 1, 2
ST_OK, ST_FAILED, ST_BUSY = 0, 2, 3

DTMCS_DMIRESET = 1 << 16
DTMCS_DMIHARDRESET = 1 << 17


def dmi_pack(abits, addr, data, op):
    return (addr << 34) | ((data & 0xFFFFFFFF) << 2) | op


def dmi_unpack(abits, value):
    return (value >> 34) & ((1 << abits) - 1), (value >> 2) & 0xFFFFFFFF, value & 3


def dtmcs_unpack(value):
    return {"version": value & 0xF, "abits": (value >> 4) & 0x3F, "dmistat": (value >> 10) & 3,
            "idle": (value >> 12) & 7, "dmireset": (value >> 16) & 1, "dmihardreset": (value >> 17) & 1,
            "upper": value >> 18, "bit15": (value >> 15) & 1}


class ScanPort:
    def __init__(self, dut, abits, tck_period_ns=80, tck_phase_ns=0):
        self.dut = dut
        self.abits = abits
        self.period = tck_period_ns
        self.phase = tck_phase_ns
        self.extra_delay_ns = 0
        self.update_event = cocotb.triggers.Event()

    def init_signals(self):
        d = self.dut
        d.ir_i.value = IR_IDCODE
        d.capture_i.value = 0
        d.shift_i.value = 0
        d.update_i.value = 0
        d.tdi_i.value = 0

    async def _tck_loop(self):
        """TCK tự dựng (không dùng Clock) để đổi chu kỳ và pha giữa chừng."""
        d = self.dut
        d.clk_tck_i.value = 0
        while True:
            if self.extra_delay_ns:
                await Timer(self.extra_delay_ns, unit="ns")
                self.extra_delay_ns = 0
            await Timer(self.period * 500, unit="ps")
            d.clk_tck_i.value = 1
            await Timer(self.period * 500, unit="ps")
            d.clk_tck_i.value = 0

    async def start_clock(self):
        self.extra_delay_ns = self.phase
        cocotb.start_soon(self._tck_loop())

    def set_period(self, period_ns, phase_ns=0):
        """Đổi chu kỳ TCK (và chèn thêm độ trễ pha) từ chu kỳ kế tiếp."""
        self.period = period_ns
        self.extra_delay_ns = phase_ns

    async def idle(self, n):
        for _ in range(n):
            await FallingEdge(self.dut.clk_tck_i)

    async def dr_scan(self, ir, value, length, idle=0):
        """Một lần quét DR; trả về giá trị đã dịch ra (bit đầu tiên ở LSB)."""
        d = self.dut
        await FallingEdge(d.clk_tck_i)
        d.ir_i.value = ir
        d.capture_i.value = 1                      # Capture-DR
        await FallingEdge(d.clk_tck_i)
        d.capture_i.value = 0
        d.shift_i.value = 1                        # Shift-DR
        out = 0
        for i in range(length):
            out |= int(d.tdo_o.value) << i         # TDO hiện tại (đã ổn định sau sườn lên trước)
            d.tdi_i.value = (value >> i) & 1
            await FallingEdge(d.clk_tck_i)
        d.shift_i.value = 0
        d.tdi_i.value = 0
        d.update_i.value = 1                       # Update-DR
        await RisingEdge(d.clk_tck_i)
        self.update_event.set()
        await FallingEdge(d.clk_tck_i)
        self.update_event.clear()
        d.update_i.value = 0
        for _ in range(idle):                      # Run-Test/Idle
            await FallingEdge(d.clk_tck_i)
        return out

    # ----------------------------------------------------------------- thanh ghi của DTM
    async def idcode(self, idle=0):
        return await self.dr_scan(IR_IDCODE, 0, 32, idle)

    async def dtmcs(self, write=0, idle=0):
        return dtmcs_unpack(await self.dr_scan(IR_DTMCS, write, 32, idle))

    async def dmi(self, op, addr, data, idle=0):
        """Quét DMI; trả (address, data, op) của lần Capture-DR (kết quả giao dịch trước)."""
        raw = await self.dr_scan(IR_DMI, dmi_pack(self.abits, addr, data, op), self.abits + 34, idle)
        return dmi_unpack(self.abits, raw)
