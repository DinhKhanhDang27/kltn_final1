"""Test mức SoC top_fpga với ROM chỉ có bootloader (rom_dev.hex): banner, nạp ảnh qua UART, selftest trong SRAM.

Nhóm test: TS1 reset → banner bộ nạp · TS2 nạp selftest.elf qua UART rồi chạy trên Ibex (SELFTEST PASS) ·
TS3 khối hỏng bị NAK rồi gửi lại · TS4 header sai magic bị CAN.
"""
import cocotb
from cocotb.triggers import ClockCycles

from top_common import bp, Soc, selftest_image, build_header


@cocotb.test()
async def test_ts1_banner(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    await soc.wait_bytes(b"svp-boot 1", 2_000_000)
    await soc.wait_bytes(bytes([bp.CTL_READY]), 1_000_000)
    dut._log.info("banner: %r", bytes(soc.rx))


@cocotb.test()
async def test_ts2_load_selftest(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    image, addr, entry = selftest_image()
    await soc.load(image, addr, entry)
    await soc.wait_bytes(b"SELFTEST PASS", 10_000_000)
    assert b"FAIL" not in bytes(soc.rx), bytes(soc.rx)
    dut._log.info("uart: %r", bytes(soc.rx))


@cocotb.test()
async def test_ts3_block_nak_retry(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    image, addr, entry = selftest_image()
    await soc.load(image, addr, entry, corrupt_block=1)
    await soc.wait_bytes(b"SELFTEST PASS", 10_000_000)


@cocotb.test()
async def test_ts4_bad_magic(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    await soc.wait_bytes(bytes([bp.CTL_READY]), 1_000_000)
    hdr = bytearray(build_header(0x10000000, 0x10000080, 64, 0))
    hdr[0] ^= 0xFF
    await soc.send(bytes(hdr))
    assert await soc.next_ctl(2_000_000) == bp.CTL_CAN
    assert await soc.next_byte(1_000_000) in (bp.ERR_MAGIC, bp.ERR_HDR_CRC)
