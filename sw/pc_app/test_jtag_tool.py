"""Test cho jtag_tool.py trên mô hình Python (ModelTransport): không cần board (D109)."""
from __future__ import annotations

import io
import struct

import pytest

import boot_proto as bp
import jtag_tool as jt
from dmi_proto import SBCS, SBCS_ACCESS32


def make():
    t = jt.ModelTransport()
    return t, jt.Dbg(t)


def test_constants_from_c_sources():
    c = jt.soc_constants()
    assert c["SRAM_BASE"] == 0x1000_0000
    assert c["SYSCTRL_BASE"] == 0x4000_6000
    assert c["SYSCTRL_CPU_CTRL"] == 0x4000_6028
    assert c["SYSCTRL_SCRATCH0"] == 0x4000_6020 and c["SYSCTRL_SCRATCH1"] == 0x4000_6024


def test_idcode_and_activate():
    t, d = make()
    assert d.idcode() == 0x15D17DB3
    d.activate()
    assert d.read(d.c["SYSCTRL_ID"]) == [0x5359_5343]


def test_block_write_read_roundtrip_to_sram_end():
    t, d = make()
    d.activate()
    base = d.c["SRAM_BASE"]
    words = [(i * 0x01010101 + 7) & 0xFFFFFFFF for i in range(50)]
    d.write(base + 0x100, words)
    assert d.read(base + 0x100, 50) == words
    # đọc đúng word cuối của SRAM: không được đọc thừa ra vùng trống (DECERR)
    last = base + t.sram_bytes - 4
    d.write(last, [0xCAFEBABE])
    assert d.read(last - 4, 2)[1] == 0xCAFEBABE
    assert d.read(last) == [0xCAFEBABE]


def test_unmapped_read_reports_decerr_and_clears():
    t, d = make()
    d.activate()
    with pytest.raises(jt.JtagError, match="DECERR"):
        d.read(0x2000_0000)
    # lỗi đã được xóa: truy cập kế tiếp chạy bình thường
    assert d.read(d.c["SYSCTRL_ID"]) == [0x5359_5343]


def test_bytes_helpers_pad_and_trim():
    t, d = make()
    d.activate()
    blob = bytes(range(1, 11))                 # 10 byte, không chia hết cho 4
    d.write_bytes(d.c["SRAM_BASE"], blob)
    assert d.read_bytes(d.c["SRAM_BASE"], 10) == blob


def test_load_sequence():
    t, d = make()
    released = []
    t.on_release = lambda m: released.append((m.sys[m.c["SYSCTRL_SCRATCH0"]], m.sys[m.c["SYSCTRL_SCRATCH1"]]))
    blob = bytes((i * 7) & 0xFF for i in range(4801))
    logs = []
    d.load(blob, 0x1000_0000, 0x1000_0080, log=logs.append)
    assert t.ndmresets == 1
    assert released == [(bp.JTAG_HANDOFF, 0x1000_0080)], "CPU phải được thả sau khi SCRATCH đã đặt"
    assert t.sys[t.c["SYSCTRL_CPU_CTRL"]] == 0
    got = b"".join(struct.pack("<I", t.mem.get(0x1000_0000 + 4 * i, 0)) for i in range(1201))[:4801]
    assert got == blob
    assert any("khớp" in m for m in logs)


def test_load_no_run_keeps_cpu_held():
    t, d = make()
    d.load(b"\x01\x02\x03\x04", 0x1000_0000, 0x1000_0000, run=False, log=lambda m: None)
    assert t.sys[t.c["SYSCTRL_CPU_CTRL"]] == 1 and t.sys[t.c["SYSCTRL_SCRATCH0"]] == 0


def _put_console(t, base, text: bytes, size=1024, wr0=0):
    """Mô phỏng firmware ghi vào jcons (fw/lib/jcons.h)."""
    wr = wr0
    for b in text:
        a = base + 12 + (wr % size)
        word = t.mem.get(a & ~3, 0)
        sh = 8 * (a & 3)
        t.mem[a & ~3] = (word & ~(0xFF << sh)) | (b << sh)
        wr += 1
    t.mem[base] = jt.JCONS_MAGIC
    t.mem[base + 4] = size
    t.mem[base + 8] = wr & 0xFFFFFFFF
    return wr


def test_console_incremental_and_wrap():
    t, d = make()
    d.activate()
    base = 0x1000_1308
    con = jt.Console(d, base)
    assert con.poll() == b""                            # chưa có magic
    wr = _put_console(t, base, b"selftest start\r\n")
    assert con.poll() == b"selftest start\r\n"
    assert con.poll() == b""
    msg = bytes(65 + i % 26 for i in range(1000))      # quấn qua cuối bộ đệm
    wr = _put_console(t, base, msg, wr0=wr)
    assert con.poll() == msg


def test_console_reports_lost_bytes():
    t, d = make()
    d.activate()
    base = 0x1000_2000
    con = jt.Console(d, base)
    wr = _put_console(t, base, b"a")
    assert con.poll() == b"a"
    _put_console(t, base, b"x" * 1500, wr0=wr)          # ghi quá cỡ bộ đệm trước khi PC đọc
    out = con.poll()
    assert b"[m\xe1\xba\xa5t 476 byte]" in out and out.endswith(b"x" * 1024)


def test_dmi_busy_status_raises():
    t, d = make()

    class Busy(jt.ModelTransport):
        def dr(self, length, values):
            out = super().dr(length, values)
            return out[:-1] + [out[-1] | 3] if self.irv == jt.IR_DMI else out

    d = jt.Dbg(Busy())
    with pytest.raises(jt.JtagError, match="bận"):
        d.wr_dm(SBCS, SBCS_ACCESS32)


def test_cli_rd_with_model(capsys):
    assert jt.main(["--model", "rd", "0x40006000"]) == 0
    assert "0x40006000: 0x53595343" in capsys.readouterr().out


def test_stp_transport_protocol():
    """Định dạng dòng lệnh gửi vjtag_server.tcl và đọc phản hồi (bỏ dòng Info và mã màu ANSI của pty)."""
    st = jt.StpTransport.__new__(jt.StpTransport)

    class P:
        def __init__(self):
            self.stdin = io.StringIO()

    st.p = P()
    st.out = io.StringIO("\x1b[0;32mInfo: x\n\x1b[0mok\n0000000000A 00000000001\n")
    st.ir(17)
    assert st.dr(41, [0x10, 0x2]) == [0xA, 0x1]
    sent = st.p.stdin.getvalue().splitlines()
    assert sent == ["ir 17", "dr 41 00000000010 00000000002"]
