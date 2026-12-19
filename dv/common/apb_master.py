"""Bộ lái APB4 dùng chung cho testbench cocotb (D55). Khớp `apb_pkg::apb_req_t / apb_rsp_t`.

    apb_req_t = {psel, penable, pwrite, paddr[31:0], pwdata[31:0], pstrb[3:0], pprot[2:0]}  (74 bit)
    apb_rsp_t = {pready, prdata[31:0], pslverr}                                              (34 bit)

Dùng: `apb = ApbMaster(dut)` rồi `await apb.write(addr, data)`, `await apb.read(addr)`.
Nhiều coroutine dùng chung một bus: các giao dịch được tuần tự hóa bằng khóa nội bộ.
Hỗ trợ `pready` thấp (chờ), `pstrb`, và kiểm `pslverr` (mặc định báo lỗi bằng AssertionError).
"""
from cocotb.triggers import ClockCycles, ReadOnly, RisingEdge
from cocotb.triggers import Lock


def apb_pack(psel, penable, pwrite, addr, data, strb=0xF, prot=0):
    return (psel << 73) | (penable << 72) | (pwrite << 71) | (addr << 39) | (data << 7) | (strb << 3) | prot


class ApbMaster:
    def __init__(self, dut, clk=None, req="apb_req_i", rsp="apb_rsp_o", timeout=1000):
        self.dut = dut
        self.clk = clk if clk is not None else dut.clk_i
        self.req = getattr(dut, req)
        self.rsp = getattr(dut, rsp)
        self.timeout = timeout
        self.lock = Lock()

    def idle(self):
        self.req.value = 0

    async def _xfer(self, pwrite, addr, data, strb):
        async with self.lock:
            self.req.value = apb_pack(1, 0, pwrite, addr, data, strb)      # pha SETUP
            await RisingEdge(self.clk)
            self.req.value = apb_pack(1, 1, pwrite, addr, data, strb)      # pha ACCESS
            for _ in range(self.timeout):
                await ReadOnly()
                rsp = int(self.rsp.value)
                if (rsp >> 33) & 1:                                         # pready
                    break
                await RisingEdge(self.clk)
            else:
                raise TimeoutError(f"APB: pready không lên khi truy cập {addr:#x}")
            await RisingEdge(self.clk)
            self.req.value = 0
            await RisingEdge(self.clk)
        return rsp

    async def write(self, addr, data, strb=0xF, expect_err=False):
        rsp = await self._xfer(1, addr, data & 0xFFFFFFFF, strb)
        assert bool(rsp & 1) == expect_err, f"PSLVERR = {rsp & 1} khi ghi {addr:#x}"

    async def read(self, addr, expect_err=False):
        rsp = await self._xfer(0, addr, 0, 0)
        assert bool(rsp & 1) == expect_err, f"PSLVERR = {rsp & 1} khi đọc {addr:#x}"
        return (rsp >> 1) & 0xFFFFFFFF
