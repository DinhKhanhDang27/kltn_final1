"""Test tích hợp ibex_wrapper (D84): Ibex vendor thật chạy chương trình RV32IM viết tay từ AxiRam qua hai cầu OBI→AXI.

Bộ nhớ chung (mmap) 64 KB dùng cho cả M0 (AxiRamRead, nạp lệnh) và M1 (AxiRam, dữ liệu). boot_addr = 0 nên Ibex bắt đầu ở
0x80. Chương trình dịch bằng bộ ráp nhỏ của chính test (RV32I + M + CSR), không dùng toolchain ngoài.
Nhóm test: IB1 load/store/ALU/nhân · IB2 ngắt (timer, phần mềm, fast 0) vào trình xử lý với mcause đúng ·
IB3 truy cập byte/half (be → wstrb) · IB4 lệnh sau reset (rst_ni xóa, chạy lại từ đầu).
"""
import mmap

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge
from cocotbext.axi import AxiBus, AxiRam, AxiRamRead, AxiReadBus

MEM = 1 << 16
BOOT = 0x80
VEC = 0x200          # BASE của mtvec (căn 256 byte)
HANDLER_AT = 0x300


# ---------------------------------------------------------------- bộ ráp RV32I/M/CSR tối thiểu
def r(op, rd, f3, rs1, rs2, f7):
    return op | (rd << 7) | (f3 << 12) | (rs1 << 15) | (rs2 << 20) | (f7 << 25)


def i_(op, rd, f3, rs1, imm):
    return op | (rd << 7) | (f3 << 12) | (rs1 << 15) | ((imm & 0xFFF) << 20)


def s_(f3, rs1, rs2, imm):
    return 0x23 | ((imm & 0x1F) << 7) | (f3 << 12) | (rs1 << 15) | (rs2 << 20) | (((imm >> 5) & 0x7F) << 25)


def u_(op, rd, imm20):
    return op | (rd << 7) | ((imm20 & 0xFFFFF) << 12)


def j_(rd, off):
    return (0x6F | (rd << 7) | (((off >> 20) & 1) << 31) | (((off >> 1) & 0x3FF) << 21)
            | (((off >> 11) & 1) << 20) | (((off >> 12) & 0xFF) << 12))


def lui(rd, imm20): return u_(0x37, rd, imm20)
def addi(rd, rs1, imm): return i_(0x13, rd, 0, rs1, imm)
def add(rd, rs1, rs2): return r(0x33, rd, 0, rs1, rs2, 0)
def mul(rd, rs1, rs2): return r(0x33, rd, 0, rs1, rs2, 1)
def sw(rs2, rs1, imm): return s_(2, rs1, rs2, imm)
def sh(rs2, rs1, imm): return s_(1, rs1, rs2, imm)
def sb(rs2, rs1, imm): return s_(0, rs1, rs2, imm)
def lw(rd, rs1, imm): return i_(0x03, rd, 2, rs1, imm)
def csrrw(rd, csr, rs1): return i_(0x73, rd, 1, rs1, csr)
def csrrs(rd, csr, rs1): return i_(0x73, rd, 2, rs1, csr)
def csrrsi(rd, csr, imm5): return i_(0x73, rd, 6, imm5, csr)
def jal(rd, off): return j_(rd, off)


MRET = 0x30200073
MSTATUS, MIE, MTVEC, MCAUSE = 0x300, 0x304, 0x305, 0x342


def words_to_bytes(ws):
    return b"".join((w & 0xFFFFFFFF).to_bytes(4, "little") for w in ws)


PROG_ALU = [
    lui(1, 0x1),                  # x1 = 0x1000
    addi(2, 0, 0x55),             # x2 = 0x55
    sw(2, 1, 0),                  # [0x1000] = 0x55
    lw(3, 1, 0),                  # x3 = 0x55
    addi(3, 3, 1),                # x3 = 0x56
    sw(3, 1, 4),                  # [0x1004] = 0x56
    mul(4, 3, 2),                 # x4 = 0x56 * 0x55 = 0x1C26
    sw(4, 1, 8),                  # [0x1008] = 0x1C26
    lui(5, 0x12345),              # x5 = 0x12345000
    addi(5, 5, 0x678),            # x5 = 0x12345678
    add(6, 5, 5),                 # x6 = 0x2468ACF0
    sw(6, 1, 12),                 # [0x100C] = 0x2468ACF0
    jal(0, 0),                    # while (1)
]

PROG_BYTES = [
    lui(1, 0x1),
    lui(2, 0xAABBC),
    addi(2, 2, -0x323),           # x2 = 0xAABBBCDD
    sw(0, 1, 0),                  # [0x1000] = 0
    sb(2, 1, 1),                  # byte 1 = 0xDD
    sh(2, 1, 2),                  # half 2..3 = 0xBCDD
    jal(0, 0),
]

# trình xử lý ngắt chung ở 0x300 (bảng vector ở 0x200): ghi mcause vào [0x1000] rồi mret; chương trình chính bật MSIE | MTIE | fast0
PROG_IRQ = [
    addi(5, 0, 0x200),            # t0 = 0x200
    csrrw(0, MTVEC, 5),           # mtvec = 0x200 (Ibex: luôn vectored)
    lui(6, 0x10),                 # t1 = 0x10000
    addi(6, 6, 0x88),             # t1 = 0x10088 = fast0 | MTIE | MSIE
    csrrw(0, MIE, 6),             # mie = t1
    csrrsi(0, MSTATUS, 8),        # mstatus.MIE = 1
    jal(0, 0),                    # while (1)
]
HANDLER = [
    lui(7, 0x1),                  # t2 = 0x1000
    csrrs(28, MCAUSE, 0),         # t3 = mcause
    sw(28, 7, 0),                 # [0x1000] = mcause
    MRET,
]


class Tb:
    def __init__(self, dut):
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk_i, 20, unit="ns").start())
        self.mem = mmap.mmap(-1, MEM)
        self.iram = AxiRamRead(AxiReadBus.from_prefix(dut, "m0_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False,
                               size=MEM, mem=self.mem)
        self.dram = AxiRam(AxiBus.from_prefix(dut, "m1_axi"), dut.clk_i, dut.rst_ni, reset_active_level=False,
                           size=MEM, mem=self.mem)
        self.violations = []
        cocotb.start_soon(self._prot_monitor())

    async def _prot_monitor(self):
        """AxProt cố định theo cổng: lệnh 3'b100, dữ liệu 3'b000; M0 không bao giờ ghi."""
        d = self.dut
        while True:
            await FallingEdge(d.clk_i)
            if not int(d.rst_ni.value):
                continue
            if int(d.m0_axi_arvalid.value) and int(d.m0_axi_arprot.value) != 0b100:
                self.violations.append("M0 arprot != 100")
            if int(d.m1_axi_arvalid.value) and int(d.m1_axi_arprot.value) != 0:
                self.violations.append("M1 arprot != 000")
            if int(d.m1_axi_awvalid.value) and int(d.m1_axi_awprot.value) != 0:
                self.violations.append("M1 awprot != 000")

    def check(self):
        assert not self.violations, "; ".join(self.violations[:3])

    def load(self, prog, at=BOOT, handler=None):
        self.mem[:] = bytes(MEM)
        self.mem[at:at + 4 * len(prog)] = words_to_bytes(prog)
        if handler:
            # Ibex đặt mtvec ở chế độ vectored: ngắt đi tới BASE + 4 * cause, ngoại lệ đi tới BASE.
            # Bảng vector: mọi mục (0…31) nhảy tới trình xử lý chung ở HANDLER_AT.
            for k in range(32):
                a = VEC + 4 * k
                self.mem[a:a + 4] = words_to_bytes([jal(0, HANDLER_AT - a)])
            self.mem[HANDLER_AT:HANDLER_AT + 4 * len(handler)] = words_to_bytes(handler)

    def word(self, a):
        return int.from_bytes(self.mem[a:a + 4], "little")

    async def start(self, boot=0):
        d = self.dut
        d.boot_addr.value, d.irq_software.value, d.irq_timer.value, d.irq_fast.value = boot, 0, 0, 0
        d.rst_ni.value = 0
        await ClockCycles(d.clk_i, 5)
        d.rst_ni.value = 1


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_ib1_alu_ls_mul(dut):
    """IB1: Ibex nạp lệnh qua M0, thực hiện load/store/ALU/nhân, kết quả ghi vào RAM qua M1."""
    tb = Tb(dut)
    tb.load(PROG_ALU)
    await tb.start()
    await ClockCycles(dut.clk_i, 1500)
    assert tb.word(0x1000) == 0x55
    assert tb.word(0x1004) == 0x56
    assert tb.word(0x1008) == 0x56 * 0x55
    assert tb.word(0x100C) == 0x2468ACF0
    tb.check()


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_ib2_interrupts(dut):
    """IB2: timer, phần mềm và fast0 vào trình xử lý với mcause 0x80000007, 0x80000003, 0x80000010; không có ngắt thì không vào."""
    tb = Tb(dut)
    tb.load(PROG_IRQ, handler=HANDLER)
    await tb.start()
    await ClockCycles(dut.clk_i, 600)
    assert tb.word(0x1000) == 0, "chưa có ngắt, trình xử lý không được chạy"
    for sig, cause in ((dut.irq_timer, 0x80000007), (dut.irq_software, 0x80000003), (dut.irq_fast, 0x80000010)):
        tb.mem[0x1000:0x1004] = bytes(4)
        sig.value = 1
        await ClockCycles(dut.clk_i, 600)
        assert tb.word(0x1000) == cause, f"mcause = {tb.word(0x1000):#x}, mong đợi {cause:#x}"
        sig.value = 0
        await ClockCycles(dut.clk_i, 100)


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_ib3_byte_half_stores(dut):
    """IB3: sb/sh phát wstrb đúng qua M1: chỉ byte/half đích bị ghi."""
    tb = Tb(dut)
    tb.load(PROG_BYTES)
    await tb.start()
    await ClockCycles(dut.clk_i, 1200)
    assert tb.word(0x1000) == 0xBCDD_DD00, f"{tb.word(0x1000):#x}"


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_ib4_reset_restarts(dut):
    """IB4: reset giữa chừng rồi nhả: Ibex chạy lại chương trình từ đầu."""
    tb = Tb(dut)
    tb.load(PROG_ALU)
    await tb.start()
    await ClockCycles(dut.clk_i, 300)
    dut.rst_ni.value = 0
    await ClockCycles(dut.clk_i, 5)
    tb.mem[0x1000:0x1010] = bytes(16)
    dut.rst_ni.value = 1
    await ClockCycles(dut.clk_i, 1500)
    assert tb.word(0x1008) == 0x56 * 0x55 and tb.word(0x100C) == 0x2468ACF0


@cocotb.test(timeout_time=400, timeout_unit="us")
async def test_ib5_boot_address(dut):
    """IB5: boot_addr_i = 0x400 → Ibex bắt đầu ở 0x480 (boot_addr + 0x80)."""
    tb = Tb(dut)
    tb.load(PROG_ALU, at=0x480)
    await tb.start(boot=0x400)
    await ClockCycles(dut.clk_i, 1500)
    assert tb.word(0x100C) == 0x2468ACF0
    tb.check()
