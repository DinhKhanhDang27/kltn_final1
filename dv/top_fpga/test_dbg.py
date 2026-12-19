import cocotb
from cocotb.triggers import ClockCycles, RisingEdge
from top_common import Soc

@cocotb.test()
async def test_dbg(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    cs = dut.u_ibex.u_ibex.u_ibex_core.cs_registers_i
    last = None
    for k in range(400):
        await RisingEdge(dut.clk_i)
        ar = dut.u_ibex.m0_arvalid_o.value
        if int(ar) and int(dut.xs_arready.value) & 1:
            a = int(dut.u_ibex.m0_araddr_o.value)
            if k < 160: dut._log.info("cyc %d fetch %#x", k, a)
    for nm in ("mcause_q", "mepc_q", "mtval_q"):
        try: dut._log.info("%s = %#x", nm, int(getattr(cs, nm).value))
        except Exception as e: dut._log.info("%s err %s", nm, e)
