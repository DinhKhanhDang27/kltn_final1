"""Testbench cocotb cho đường FPGA: sysdbg_vjtag_altera + mô hình sld_virtual_jtag + sysdbg_dtm (TEST-SYSDBG4).

Chạy bằng dv/run_dm_adhoc.py --bench vjtag. Chỉ kiểm bản đồ tín hiệu của bộ bọc và đường quét -> DTM -> DMI
(IDCODE, DTMCS, ghi/đọc DMI) với mô hình quét dùng chung (jtag_scan.py). Không chứng minh chạy trên phần cứng.
"""
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

from jtag_scan import OP_NOP, OP_READ, OP_WRITE, ST_OK, ScanPort
from test_sysdbg_dtm import DmMock, dm_default

IDCODE = 0x15D17DB3


class Shim:
    """Đưa các tín hiệu virtual JTAG của mô hình sld_virtual_jtag ra dưới tên cổng của ScanPort."""

    def __init__(self, dut):
        v = dut.u_wrap.u_vjtag
        self.clk_tck_i, self.ir_i, self.capture_i = v.sim_tck, v.sim_ir_in, v.sim_cdr
        self.shift_i, self.update_i, self.tdi_i = v.sim_sdr, v.sim_udr, v.sim_tdi
        self.tdo_o = dut.tdo_o


@cocotb.test()
async def test_vjtag_path(dut):
    """TEST-SYSDBG4.1: IDCODE, DTMCS, ghi/đọc DMI qua bộ bọc sld_virtual_jtag (mô hình); reset tck nhả đồng bộ (REQ-FUNC-018)."""
    shim = Shim(dut)
    scan = ScanPort(shim, 7, 100)
    dm = DmMock(dut)
    dut.rst_ni.value = 0
    scan.init_signals()
    cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())
    await scan.start_clock()
    cocotb.start_soon(dm.run())
    await ClockCycles(dut.clk_i, 4)
    dut.rst_ni.value = 1
    await ClockCycles(dut.clk_i, 20)                      # tck chạy: reset tck nhả sau 2 sườn
    # ir_in reset về 0 -> BYPASS: TDO = TDI trễ 1 nhịp
    out = await scan.dr_scan(0x00, 0b1011_0110, 8)
    assert out == (0b1011_0110 << 1) & 0xFF
    assert await scan.idcode(idle=2) == IDCODE
    f = await scan.dtmcs(idle=2)
    assert f["version"] == 1 and f["abits"] == 7 and f["dmistat"] == 0
    cap = await scan.dmi(OP_WRITE, 0x1B, 0xC001D00D, 10)
    assert cap[2] == ST_OK
    await scan.dmi(OP_READ, 0x1B, 0, 10)
    assert await scan.dmi(OP_NOP, 0, 0, 10) == (0x1B, 0xC001D00D, ST_OK)
    assert dm.reqs == [(OP_WRITE, 0x1B, 0xC001D00D), (OP_READ, 0x1B, 0)]
    await scan.dmi(OP_READ, 0x22, 0, 10)
    assert (await scan.dmi(OP_NOP, 0, 0, 10))[1] == dm_default(0x22)
    # sim_tdo/ir_out của mô hình: ir_out do bộ bọc cấp là 0
    assert int(dut.u_wrap.u_vjtag.sim_ir_out.value) == 0
