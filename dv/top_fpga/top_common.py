"""Hạ tầng DV mức SoC của top_fpga (Phạm Chí Đạt): clock, reset, bộ thu/phát UART 8N1, nạp ảnh theo giao thức BLK-BOOT-001.

Firmware dựng với BAUD = 1 562 500 (build/fw_sim, `make -C fw OUT=... BAUD=1562500`): NCO = 2^20·BAUD/50 MHz = 32768,
mỗi bit đúng 32 chu kỳ clk_sys, nên mô phỏng nhanh hơn 13,5 lần so với 115 200 baud mà đường dữ liệu giống hệt.
"""
import sys
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "sw" / "pc_app"))

import boot_proto as bp  # noqa: E402,F401
from boot_tool import build_block, build_header, crc32, read_image, split_blocks  # noqa: E402

BIT = 32                      # chu kỳ clk mỗi bit UART
FW_SIM = ROOT / "build" / "fw_sim"


class Soc:
    def __init__(self, dut, boot_sel: int = 1):
        self.dut = dut
        self.boot_sel = boot_sel
        self.rx = bytearray()
        self.seen = 0
        self.line_start = 0

    async def start(self):
        d = self.dut
        cocotb.start_soon(Clock(d.clk_i, 20, unit="ns").start())
        # Verilator khởi tạo hai trạng thái ngẫu nhiên và chỉ reset bất đồng bộ khi thấy cạnh xuống của rst_ni, nên
        # phải cho reset lên 1 trước rồi mới hạ (nếu bắt đầu ở 0 thì các FF của Ibex giữ giá trị ngẫu nhiên).
        d.rst_por_ni.value = 1
        d.pll_locked_i.value = 1
        d.boot_sel_i.value = self.boot_sel
        d.uart_rx_i.value = 1
        d.gpio_in_i.value = 0
        # Cổng quét JTAG (D109) ở trạng thái nghỉ; jtag_rst_ni hạ cùng reset nguồn (cần cạnh xuống cho Verilator)
        d.jtag_tck_i.value = 0
        d.jtag_rst_ni.value = 1
        d.jtag_ir_i.value = 0
        d.jtag_capture_i.value = 0
        d.jtag_shift_i.value = 0
        d.jtag_update_i.value = 0
        d.jtag_tdi_i.value = 0
        await ClockCycles(d.clk_i, 3)
        d.rst_por_ni.value = 0
        d.jtag_rst_ni.value = 0
        await ClockCycles(d.clk_i, 20)
        d.rst_por_ni.value = 1
        d.jtag_rst_ni.value = 1
        cocotb.start_soon(self._monitor())

    async def _monitor(self):
        d = self.dut
        while True:
            await FallingEdge(d.uart_tx_o)
            await ClockCycles(d.clk_i, BIT // 2)
            if d.uart_tx_o.value != 0:
                continue                      # glitch
            v = 0
            for i in range(8):
                await ClockCycles(d.clk_i, BIT)
                v |= int(d.uart_tx_o.value) << i
            await ClockCycles(d.clk_i, BIT)   # bit stop
            self.rx.append(v)
            if v == 10:
                self.dut._log.info("uart> %r", bytes(self.rx[self.line_start:]))
                self.line_start = len(self.rx)

    async def send(self, data: bytes):
        d = self.dut
        for b in data:
            d.uart_rx_i.value = 0
            await ClockCycles(d.clk_i, BIT)
            for i in range(8):
                d.uart_rx_i.value = (b >> i) & 1
                await ClockCycles(d.clk_i, BIT)
            d.uart_rx_i.value = 1
            await ClockCycles(d.clk_i, BIT)

    async def wait_bytes(self, pattern: bytes, max_cycles: int, start: int | None = None) -> int:
        """Chờ `pattern` xuất hiện trong luồng nhận kể từ chỉ số `start` (mặc định: chỗ đã đọc tới); trả về chỉ số sau pattern."""
        pos = self.seen if start is None else start
        waited = 0
        while True:
            i = bytes(self.rx).find(pattern, pos)
            if i >= 0:
                self.seen = i + len(pattern)
                return self.seen
            if waited >= max_cycles:
                raise AssertionError(f"không thấy {pattern!r} sau {waited} chu kỳ; nhận được: {bytes(self.rx)!r}")
            await ClockCycles(self.dut.clk_i, 256)
            waited += 256

    async def next_ctl(self, max_cycles: int) -> int:
        """Byte điều khiển kế tiếp (ACK/NAK/CAN), bỏ qua 'C' và chữ khác."""
        waited = 0
        while True:
            while self.seen < len(self.rx):
                b = self.rx[self.seen]
                self.seen += 1
                if b in (bp.CTL_ACK, bp.CTL_NAK, bp.CTL_CAN):
                    return b
            if waited >= max_cycles:
                raise AssertionError(f"không có phản hồi điều khiển; nhận được: {bytes(self.rx)!r}")
            await ClockCycles(self.dut.clk_i, 64)
            waited += 64

    async def next_byte(self, max_cycles: int) -> int:
        waited = 0
        while self.seen >= len(self.rx):
            if waited >= max_cycles:
                raise AssertionError("hết thời gian chờ byte")
            await ClockCycles(self.dut.clk_i, 64)
            waited += 64
        b = self.rx[self.seen]
        self.seen += 1
        return b

    async def load(self, image: bytes, load_addr: int, entry: int, corrupt_block: int | None = None, wait_cycles: int = 4_000_000):
        """Nạp một ảnh theo giao thức UART; `corrupt_block` làm hỏng CRC của khối đó ở lần gửi đầu (thử NAK)."""
        await self.wait_bytes(bytes([bp.CTL_READY]), 1_000_000)
        await self.send(build_header(load_addr, entry, len(image), crc32(image)))
        assert await self.next_ctl(wait_cycles) == bp.CTL_ACK, "header không được ACK"
        for seq, data in enumerate(split_blocks(image)):
            frame = build_block(seq, data)
            if corrupt_block == seq:
                bad = bytearray(frame)
                bad[-1] ^= 0xFF
                await self.send(bytes(bad))
                assert await self.next_ctl(wait_cycles) == bp.CTL_NAK, f"khối {seq} hỏng mà không bị NAK"
                assert await self.next_byte(wait_cycles) == seq & 0xFF
            await self.send(frame)
            assert await self.next_ctl(wait_cycles) == bp.CTL_ACK, f"khối {seq} không được ACK"
            assert await self.next_byte(wait_cycles) == seq & 0xFF
        await self.send(bytes([bp.CTL_END]))
        assert await self.next_ctl(wait_cycles) == bp.CTL_ACK, "END không được ACK"
        await self.wait_bytes(b"GO", wait_cycles)


def selftest_image():
    return read_image(FW_SIM / "selftest.elf", None, None)
