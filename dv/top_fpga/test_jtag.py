"""Test mức SoC của đường JTAG → AXI (D108, D109): sysdbg_dtm + dmi_axi trên master M3 của crossbar.

Trình tự nạp như jtag_tool.py trên board: dmactive → đọc SYSCTRL ID → CPU_CTRL.hold = 1 → ndmreset (dọn giao dịch dở của
CPU) → ghi ảnh selftest vào SRAM bằng SBA tự tăng → SCRATCH1 = entry, SCRATCH0 = JTAG_HANDOFF → hold = 0 → bootloader
nhảy vào ảnh, UART in "SELFTEST PASS". Thêm: đọc vùng không có slave (DECERR → sberror 2), vùng SDRAM giữ chỗ
(SLVERR → sberror 7). TCK = 160 ns (chậm hơn clk 20 ns, đúng giả định CDC của sysdbg_dtm).
"""
import struct
import sys
from pathlib import Path

import cocotb
from cocotb.triggers import ClockCycles

from top_common import Soc, bp, selftest_image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "sysdbg"))
from jtag_scan import OP_NOP, OP_READ, OP_WRITE, ScanPort  # noqa: E402

DMCONTROL, SBCS, SBADDRESS0, SBDATA0 = 0x10, 0x38, 0x39, 0x3C
SBAUTOINC, SBREADONADDR, SBACCESS32 = 1 << 16, 1 << 20, 2 << 17
SYSCTRL = 0x4000_6000
SYSCTRL_ID, SCRATCH0, SCRATCH1, CPU_CTRL = 0x00, 0x20, 0x24, 0x28
IDCODE = 0x15D17DB3


class Jtag:
    def __init__(self, dut):
        self.scan = ScanPort(dut, 7, tck_period_ns=160, prefix="jtag_")

    async def start(self):
        self.scan.init_signals()
        await self.scan.start_clock()
        await self.scan.idle(4)

    async def dmi(self, op, addr, data=0):
        """Một lệnh DMI rồi một NOP để lấy kết quả; lỗi nếu DTM báo bận/lỗi."""
        await self.scan.dmi(op, addr, data, idle=2)
        _, rdata, st = await self.scan.dmi(OP_NOP, 0, 0, idle=2)
        assert st == 0, f"DMI op={op} addr={addr:#x}: trạng thái {st}"
        return rdata

    async def wr(self, addr, data):
        await self.dmi(OP_WRITE, addr, data)

    async def rd(self, addr):
        return await self.dmi(OP_READ, addr)

    async def bus_read(self, addr):
        await self.wr(SBCS, SBACCESS32 | SBREADONADDR)
        await self.wr(SBADDRESS0, addr)
        return await self.rd(SBDATA0), await self.rd(SBCS)

    async def bus_write(self, addr, val):
        await self.wr(SBCS, SBACCESS32)
        await self.wr(SBADDRESS0, addr)
        await self.wr(SBDATA0, val)
        return await self.rd(SBCS)

    async def bus_write_block(self, addr, blob):
        """Ghi liên tiếp bằng tự tăng: mỗi word đúng một lần quét DMI (kết quả kiểm ở lần quét sau)."""
        await self.wr(SBCS, SBACCESS32 | SBAUTOINC)
        await self.wr(SBADDRESS0, addr)
        blob = blob + b"\0" * (-len(blob) % 4)
        for i in range(0, len(blob), 4):
            (w,) = struct.unpack_from("<I", blob, i)
            _, _, st = await self.scan.dmi(OP_WRITE, SBDATA0, w, idle=2)
            assert st == 0, f"word {i // 4}: DMI trạng thái {st}"
        sbcs = await self.rd(SBCS)
        assert (sbcs >> 12) & 7 == 0 and not (sbcs >> 22) & 1, f"sbcs sau khi ghi khối = {sbcs:#x}"
        assert await self.rd(SBADDRESS0) == addr + len(blob)


@cocotb.test(timeout_time=60, timeout_unit="ms")
async def test_tj1_idcode_and_bus(dut):
    """TJ1: IDCODE qua quét; đọc SYSCTRL ID qua SBA; ghi/đọc SRAM; DECERR và SLVERR báo đúng sberror."""
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    jt = Jtag(dut)
    await jt.start()
    assert await jt.scan.idcode(idle=1) == IDCODE
    await jt.wr(DMCONTROL, 1)
    val, sbcs = await jt.bus_read(SYSCTRL + SYSCTRL_ID)
    assert val == 0x53595343 and (sbcs >> 12) & 7 == 0, f"SYSCTRL ID {val:#x}, sbcs {sbcs:#x}"
    sbcs = await jt.bus_write(0x1000_3F00, 0xA5A5_5A5A)
    assert (sbcs >> 12) & 7 == 0
    val, _ = await jt.bus_read(0x1000_3F00)
    assert val == 0xA5A5_5A5A
    # 0x2000_0000: không có slave → crossbar trả DECERR → sberror 2
    _, sbcs = await jt.bus_read(0x2000_0000)
    assert (sbcs >> 12) & 7 == 2, f"DECERR: sbcs {sbcs:#x}"
    await jt.wr(SBCS, SBACCESS32 | (7 << 12))
    # 0x8000_0000: axi_null_slave giữ chỗ SDRAM trả SLVERR → sberror 7
    _, sbcs = await jt.bus_read(0x8000_0000)
    assert (sbcs >> 12) & 7 == 7, f"SLVERR: sbcs {sbcs:#x}"


@cocotb.test(timeout_time=400, timeout_unit="ms")
async def test_tj2_load_selftest(dut):
    """TJ2: nạp selftest qua JTAG (hold, ndmreset, SBA tự tăng, SCRATCH, thả hold); UART in "jtag" và SELFTEST PASS."""
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    await soc.wait_bytes(b"svp-boot 1", 2_000_000)
    jt = Jtag(dut)
    await jt.start()
    await jt.wr(DMCONTROL, 1)
    image, addr, entry = selftest_image()
    await jt.bus_write(SYSCTRL + CPU_CTRL, 1)          # giữ CPU ở reset (D87)
    await jt.wr(DMCONTROL, 3)                           # ndmreset: reset hệ thống, CPU vẫn bị giữ
    await ClockCycles(dut.clk_i, 64)
    await jt.bus_write_block(addr, image)
    # đọc lại vài word để chắc ảnh nằm trong SRAM
    for off in (0, len(image) // 2 & ~3, (len(image) - 4) & ~3):
        val, _ = await jt.bus_read(addr + off)
        assert val == struct.unpack_from("<I", image + b"\0\0\0", off)[0], f"SRAM +{off:#x}"
    await jt.bus_write(SYSCTRL + SCRATCH1, entry)
    await jt.bus_write(SYSCTRL + SCRATCH0, bp.JTAG_HANDOFF)
    start = len(soc.rx)
    await jt.bus_write(SYSCTRL + CPU_CTRL, 0)          # thả CPU: bootloader đọc SCRATCH0 và nhảy vào entry
    await soc.wait_bytes(b"jtag\r\n", 2_000_000, start=start)
    await soc.wait_bytes(b"SELFTEST PASS", 10_000_000)
