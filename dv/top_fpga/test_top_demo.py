"""Test mức SoC top_fpga với ROM chứa bootloader + selftest nhúng (rom_demo.hex), SW[17] = 0 → chạy ứng dụng nhúng.

Nhóm test: TS5 chạy thẳng ứng dụng nhúng, không nạp qua UART · TS6 SW[17] = 1 vẫn ở lại bộ nạp (không chạy ứng dụng).
"""
import cocotb

from top_common import bp, Soc


@cocotb.test()
async def test_ts5_embedded_app(dut):
    soc = Soc(dut, boot_sel=0)
    await soc.start()
    # Selftest đầy đủ xong sau khoảng 1,8 triệu chu kỳ; dừng ngay khi có dòng kết luận (PASS hoặc FAIL) để mutant làm
    # treo selftest không bắt test chờ lâu.
    pos = await soc.wait_bytes(b"SELFTEST ", 4_000_000)
    await soc.wait_bytes(b"\r\n", 200_000, start=pos)
    verdict = bytes(soc.rx[pos:soc.seen])
    assert verdict.startswith(b"PASS"), bytes(soc.rx)


@cocotb.test()
async def test_ts6_sw17_stays_in_loader(dut):
    soc = Soc(dut, boot_sel=1)
    await soc.start()
    await soc.wait_bytes(bytes([bp.CTL_READY]), 1_000_000)
    assert b"SELFTEST" not in bytes(soc.rx)
