#!/usr/bin/env python3
"""jtag_tool — đọc/ghi bus, nạp chương trình và xem console của SoC trên DE0-Nano qua JTAG (D108, D109).

Đường đi: PC → quartus_stp (util/jtag/vjtag_server.tcl) → USB-Blaster → sld_virtual_jtag → sysdbg_dtm → dmi_axi
(System Bus Access của Debug Spec 0.13.2) → crossbar AXI (master M3).

Lệnh:
    jtag_tool.py idcode                         đọc IDCODE của DTM (0x15d17db3) và dmstatus
    jtag_tool.py rd ADDR [N]                    đọc N word từ ADDR
    jtag_tool.py wr ADDR VAL                    ghi một word
    jtag_tool.py load FILE [--addr A] [--entry E] [--no-run] [--console S]
                                                nạp .elf hoặc .img vào SRAM rồi chạy (giữ CPU, ndmreset, ghi ảnh,
                                                kiểm lại, SCRATCH1 = entry, SCRATCH0 = JTAG_HANDOFF, thả CPU)
    jtag_tool.py console --elf FILE [--seconds S]   in console bộ đệm vòng (ký hiệu `jcons` trong ELF)
    jtag_tool.py reset [--hold]                 reset hệ thống qua ndmreset (--hold: giữ CPU ở reset)
Tùy chọn chung: --model dùng mô hình Python thay cho board (thử công cụ không cần phần cứng).

Hằng số địa chỉ lấy từ nguồn sinh/khai báo duy nhất: fw/common/soc_map.h (bản đồ bộ nhớ), sw/include/sysctrl_regs.h
(thanh ghi SYSCTRL, sinh từ rtl/sysctrl/sysctrl_regs.yml), boot_proto.py (JTAG_HANDOFF).
Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import struct
import subprocess
import sys
import time
from pathlib import Path

if os.name == "posix":
    import pty

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "util"))

import boot_proto as bp  # noqa: E402
from dmi_proto import (DMCONTROL, DMCONTROL_DMACTIVE, DMCONTROL_NDMRESET, DMSTATUS, IR_DMI, IR_DTMCS,  # noqa: E402
                       IR_IDCODE, OP_NOP, OP_READ, OP_WRITE, SBADDRESS0, SBCS, SBCS_ACCESS32, SBCS_AUTOINC,
                       SBCS_BUSYERROR, SBCS_READONADDR, SBCS_READONDATA, SBDATA0, SBERR_NAMES, ST_BUSY, ST_OK,
                       DTMCS_DMIRESET, dmi_len, dmi_pack, dmi_unpack, sberror)

ABITS = 7
JCONS_MAGIC = 0x4E4F434A


class JtagError(RuntimeError):
    pass


# ----------------------------------------------------------------------------- hằng số từ nguồn C
def _defines(path: Path) -> dict[str, str]:
    out = {}
    for m in re.finditer(r"^\s*#define\s+([A-Z0-9_]+)\s+(.+?)\s*(?:/\*.*)?$", path.read_text(), re.M):
        out[m.group(1)] = m.group(2)
    return out


def _eval(expr: str, defs: dict[str, str], depth: int = 0) -> int:
    if depth > 8:
        raise ValueError(f"định nghĩa lồng quá sâu: {expr}")
    expr = re.sub(r"(0x[0-9A-Fa-f]+|\d+)[uUlL]+\b", r"\1", expr)

    def sub(m):
        name = m.group(0)
        if name not in defs:
            raise KeyError(name)
        return str(_eval(defs[name], defs, depth + 1))

    expr = re.sub(r"\b[A-Z_][A-Z0-9_]*\b", sub, expr)
    if not re.fullmatch(r"[0-9a-fA-Fx+\-*() <>|&]+", expr):
        raise ValueError(f"biểu thức lạ: {expr}")
    return int(eval(expr, {"__builtins__": {}}))  # noqa: S307 — chỉ chứa số và toán tử đã kiểm


def soc_constants(root: Path = ROOT) -> dict[str, int]:
    soc = _defines(root / "fw" / "common" / "soc_map.h")
    regs = _defines(root / "sw" / "include" / "sysctrl_regs.h")
    c = {k: _eval(soc[k], soc) for k in ("SRAM_BASE", "SYSCTRL_BASE")}
    for k in ("ID", "SCRATCH0", "SCRATCH1", "CPU_CTRL"):
        c[f"SYSCTRL_{k}"] = c["SYSCTRL_BASE"] + _eval(regs[f"SYSCTRL_{k}_OFFSET"], regs)
    c["SYSCTRL_ID_VALUE"] = 0x5359_5343
    return c


# ----------------------------------------------------------------------------- lớp truyền
_ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


class StpTransport:
    """Quét qua quartus_stp + vjtag_server.tcl. Gộp nhiều lần quét DR vào một dòng lệnh để giảm số lượt đi về."""

    def __init__(self, hw_index: int = 0, stp: str = "quartus_stp", timeout: float = 60.0):
        tcl = ROOT / "util" / "jtag" / "vjtag_server.tcl"
        # quartus_stp giữ stdout trong bộ đệm tới khi thoát nếu stdout là pipe (đo trên Quartus 24.1, 2026-12-22):
        # trên POSIX cho stdout một pseudo-tty để từng dòng phản hồi về ngay; Quartus khi đó tô màu, _cmd lọc mã ANSI.
        out_fd = None
        if os.name == "posix":
            master, slave = pty.openpty()
            out_fd = slave
        try:
            self.p = subprocess.Popen([stp, "-t", str(tcl), str(hw_index)], stdin=subprocess.PIPE,
                                      stdout=out_fd if out_fd is not None else subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True, bufsize=1)
        except FileNotFoundError as exc:
            raise JtagError("không chạy được quartus_stp: source env.sh (Quartus 24.1 trong PATH)") from exc
        if out_fd is not None:
            os.close(out_fd)
            self.out = os.fdopen(master, "r", buffering=1, errors="replace")
        else:
            self.out = self.p.stdout
        t0 = time.time()
        while True:
            line = self._readline()
            if line is None:
                raise JtagError("quartus_stp thoát trước khi sẵn sàng")
            if line.startswith("ready"):
                self.info = line[6:]
                break
            if line.startswith("err"):
                raise JtagError(line[4:])
            if time.time() - t0 > timeout:
                raise JtagError("quá thời gian chờ quartus_stp")

    def _readline(self) -> str | None:
        """Một dòng của quartus_stp đã bỏ mã màu ANSI; None khi hết (pty trả EIO khi tiến trình thoát)."""
        try:
            r = self.out.readline()
        except OSError:
            return None
        if not r:
            return None
        return _ANSI.sub("", r).strip()

    def _cmd(self, line: str) -> str:
        self.p.stdin.write(line + "\n")
        self.p.stdin.flush()
        while True:
            r = self._readline()
            if r is None:
                raise JtagError("quartus_stp đã thoát")
            if r.startswith("Info") or r.startswith("Warning") or r == "":
                continue
            if r.startswith("err"):
                raise JtagError(r[4:])
            return r

    def ir(self, value: int):
        self._cmd(f"ir {value}")

    def dr(self, length: int, values: list[int]) -> list[int]:
        digits = (length + 3) // 4
        out = []
        for i in range(0, len(values), 64):                   # tối đa 64 lần quét mỗi dòng
            chunk = values[i:i + 64]
            r = self._cmd(f"dr {length} " + " ".join(f"{v:0{digits}X}" for v in chunk))
            out += [int(x, 16) for x in r.split()]
        return out

    def close(self):
        try:
            self.p.stdin.write("quit\n")
            self.p.stdin.flush()
            self.p.wait(timeout=10)
        except Exception:  # noqa: BLE001
            self.p.kill()


class ModelTransport:
    """Mô hình Python của sysdbg_dtm + dmi_axi + bus (SRAM, SYSCTRL, vùng trống DECERR) để thử công cụ không cần board.

    Giao dịch bus hoàn tất ngay (không bao giờ bận). Hành vi theo Debug Spec 0.13.2 §6.1, §3.12 và D109.
    """

    def __init__(self, consts: dict[str, int] | None = None, sram_bytes: int = 16384, idcode: int = 0x15D17DB3):
        self.c = consts or soc_constants()
        self.sram_bytes = sram_bytes
        self.idcode = idcode
        self.irv = 0
        self.mem: dict[int, int] = {}
        self.sys = {self.c["SYSCTRL_ID"]: self.c["SYSCTRL_ID_VALUE"], self.c["SYSCTRL_SCRATCH0"]: 0,
                    self.c["SYSCTRL_SCRATCH1"]: 0, self.c["SYSCTRL_CPU_CTRL"]: 0}
        self.dmactive = 0
        self.sb = {"busyerr": 0, "rdaddr": 0, "access": 2, "autoinc": 0, "rddata": 0, "err": 0, "addr": 0, "data": 0}
        self.last = (0, 0, ST_OK)
        self.ndmresets = 0
        self.on_release = None            # hàm gọi khi CPU_CTRL.hold 1 → 0 (thử console)

    # --- bus
    def _bus(self, write: bool, addr: int):
        sb = self.sb
        if sb["access"] != 2:
            sb["err"] = 4
            return
        if addr & 3:
            sb["err"] = 3
            return
        sram = self.c["SRAM_BASE"]
        if sram <= addr < sram + self.sram_bytes:
            if write:
                self.mem[addr] = sb["data"]
            else:
                sb["data"] = self.mem.get(addr, 0)
        elif addr in self.sys:
            if write:
                if addr == self.c["SYSCTRL_CPU_CTRL"] and self.sys[addr] == 1 and sb["data"] == 0 and self.on_release:
                    self.sys[addr] = 0
                    self.on_release(self)
                self.sys[addr] = sb["data"]
            else:
                sb["data"] = self.sys[addr]
        else:
            sb["err"] = 2
            return
        if sb["autoinc"]:
            sb["addr"] = (sb["addr"] + 4) & 0xFFFFFFFF

    def _ok(self):
        return self.dmactive and not self.sb["busyerr"] and self.sb["err"] == 0

    def _dm(self, op: int, a: int, d: int) -> int:
        sb = self.sb
        if op == OP_WRITE:
            if a == DMCONTROL:
                self.dmactive = d & 1
                if d & 3 == 3:
                    self.ndmresets += 1
                if not self.dmactive:
                    self.sb = {"busyerr": 0, "rdaddr": 0, "access": 2, "autoinc": 0, "rddata": 0, "err": 0,
                               "addr": 0, "data": 0}
            elif self.dmactive and a == SBCS:
                if d & SBCS_BUSYERROR:
                    sb["busyerr"] = 0
                sb["rdaddr"], sb["access"] = (d >> 20) & 1, (d >> 17) & 7
                sb["autoinc"], sb["rddata"] = (d >> 16) & 1, (d >> 15) & 1
                sb["err"] &= ~((d >> 12) & 7)
            elif self.dmactive and a == SBADDRESS0:
                sb["addr"] = d
                if sb["rdaddr"] and self._ok():
                    self._bus(False, sb["addr"])
            elif self.dmactive and a == SBDATA0 and self._ok():
                sb["data"] = d
                self._bus(True, sb["addr"])
            return 0
        if op == OP_READ:
            if a == DMCONTROL:
                return self.dmactive
            if a == DMSTATUS:
                return 0x82
            if a == SBCS:
                return ((1 << 29) | (sb["busyerr"] << 22) | (sb["rdaddr"] << 20) | (sb["access"] << 17)
                        | (sb["autoinc"] << 16) | (sb["rddata"] << 15) | (sb["err"] << 12) | (32 << 5) | 4)
            if a == SBADDRESS0:
                return sb["addr"]
            if a == SBDATA0:
                v = sb["data"]
                if self.dmactive and sb["rddata"] and self._ok():
                    self._bus(False, sb["addr"])
                return v
        return 0

    # --- giao diện quét
    def ir(self, value: int):
        self.irv = value

    def dr(self, length: int, values: list[int]) -> list[int]:
        out = []
        for v in values:
            if self.irv == IR_IDCODE:
                out.append(self.idcode)
            elif self.irv == IR_DTMCS:
                out.append((1 << 12) | (ABITS << 4) | 1)
            elif self.irv == IR_DMI:
                a, d, st = self.last
                out.append(dmi_pack(ABITS, a, d, st))
                na, nd, op = dmi_unpack(ABITS, v)
                self.last = (na, self._dm(op, na, nd), ST_OK)
            else:
                out.append(0)
        return out

    def close(self):
        pass


# ----------------------------------------------------------------------------- truy cập DMI và bus
class Dbg:
    def __init__(self, t, consts: dict[str, int] | None = None):
        self.t = t
        self.c = consts or soc_constants()
        self._ir = None
        self.n = dmi_len(ABITS)

    def _setir(self, v):
        if self._ir != v:
            self.t.ir(v)
            self._ir = v

    def idcode(self) -> int:
        self._setir(IR_IDCODE)
        return self.t.dr(32, [0])[0]

    def _dmireset(self):
        self._setir(IR_DTMCS)
        self.t.dr(32, [DTMCS_DMIRESET])

    def dmi_batch(self, ops: list[tuple[int, int, int]]) -> list[int]:
        """Thực hiện chuỗi (op, addr, data) rồi một NOP; trả dữ liệu đọc của từng lệnh. Lỗi nếu DTM báo bận/lỗi."""
        self._setir(IR_DMI)
        vals = [dmi_pack(ABITS, a, d, op) for op, a, d in ops] + [dmi_pack(ABITS, 0, 0, OP_NOP)]
        res = self.t.dr(self.n, vals)
        out = []
        for i, r in enumerate(res[1:]):
            _, data, st = dmi_unpack(ABITS, r)
            if st != ST_OK:
                self._dmireset()
                raise JtagError(f"DMI lệnh {i} ({ops[i][1]:#x}) trạng thái {'bận' if st == ST_BUSY else st}"
                                " (TCK nhanh hơn clk_sys, hoặc SoC không có clock?)")
            out.append(data)
        return out

    def wr_dm(self, a, d):
        self.dmi_batch([(OP_WRITE, a, d)])

    def rd_dm(self, a) -> int:
        return self.dmi_batch([(OP_READ, a, 0)])[0]

    def activate(self):
        self.wr_dm(DMCONTROL, DMCONTROL_DMACTIVE)
        st = self.rd_dm(DMSTATUS)
        if st & 0xF != 2:
            raise JtagError(f"dmstatus.version = {st & 0xF} (mong đợi 2): cầu dmi_axi không trả lời?")

    def _check(self, what: str):
        sbcs = self.rd_dm(SBCS)
        e = sberror(sbcs)
        if e or sbcs & SBCS_BUSYERROR:
            self.dmi_batch([(OP_WRITE, SBCS, SBCS_ACCESS32 | SBCS_BUSYERROR | (7 << 12))])
            raise JtagError(f"{what}: sberror = {e} ({SBERR_NAMES.get(e, '?')})"
                            + (", sbbusyerror" if sbcs & SBCS_BUSYERROR else ""))

    def read(self, addr: int, count: int = 1) -> list[int]:
        """Đọc liên tiếp: ghi sbaddress0 phát đọc word 0; mỗi lần đọc sbdata0 trả word hiện có và phát đọc word kế.
        Trước lần đọc cuối tắt sbreadondata để không đọc thừa ra ngoài vùng (có thể là vùng trống → DECERR)."""
        base = SBCS_ACCESS32 | SBCS_READONADDR | SBCS_AUTOINC
        ops = [(OP_WRITE, SBCS, base | (SBCS_READONDATA if count > 1 else 0)), (OP_WRITE, SBADDRESS0, addr)]
        ops += [(OP_READ, SBDATA0, 0)] * (count - 1)
        if count > 1:
            ops.append((OP_WRITE, SBCS, base))
        ops.append((OP_READ, SBDATA0, 0))
        res = self.dmi_batch(ops)
        data = [res[i] for i, op in enumerate(ops) if op[0] == OP_READ]
        self._check(f"đọc {addr:#010x}")
        return data

    def write(self, addr: int, words: list[int]):
        ops = [(OP_WRITE, SBCS, SBCS_ACCESS32 | SBCS_AUTOINC), (OP_WRITE, SBADDRESS0, addr)]
        ops += [(OP_WRITE, SBDATA0, w & 0xFFFFFFFF) for w in words]
        self.dmi_batch(ops)
        self._check(f"ghi {addr:#010x}")

    def write_bytes(self, addr: int, blob: bytes):
        blob = blob + b"\0" * (-len(blob) % 4)
        self.write(addr, list(struct.unpack(f"<{len(blob) // 4}I", blob)))

    def read_bytes(self, addr: int, n: int) -> bytes:
        """Đọc n byte từ địa chỉ bất kỳ: bus chỉ nhận word căn 4 byte nên đọc dư rồi cắt."""
        if n <= 0:
            return b""
        off = addr & 3
        words = self.read(addr - off, (off + n + 3) // 4)
        return struct.pack(f"<{len(words)}I", *words)[off:off + n]

    def ndmreset(self):
        self.wr_dm(DMCONTROL, DMCONTROL_DMACTIVE | DMCONTROL_NDMRESET)

    def hold(self, on: bool):
        self.write(self.c["SYSCTRL_CPU_CTRL"], [1 if on else 0])

    def recover(self):
        """Reset hệ thống và xóa cờ lỗi SBA: gỡ bus kẹt vì giao dịch dở (CPU bị giữ giữa lúc đang truy cập bus).
        ndmreset đi qua thanh ghi DMI nên làm được cả khi bus kẹt; giao dịch bị hủy để lại sberror = 7."""
        self.ndmreset()
        self.dmi_batch([(OP_WRITE, SBCS, SBCS_ACCESS32 | SBCS_BUSYERROR | (7 << 12))])

    def load(self, blob: bytes, addr: int, entry: int, run: bool = True, verify: bool = True, log=print,
             zero: tuple[int, ...] = ()):
        """zero: các word trong SRAM xóa về 0 trước khi thả CPU (hộp thư của lần chạy trước)."""
        self.activate()
        self.recover()
        sid = self.read(self.c["SYSCTRL_ID"])[0]
        if sid != self.c["SYSCTRL_ID_VALUE"]:
            raise JtagError(f"SYSCTRL ID = {sid:#x} (mong đợi {self.c['SYSCTRL_ID_VALUE']:#x})")
        self.hold(True)
        self.ndmreset()                       # dọn giao dịch dở của CPU; CPU_CTRL.hold sống qua reset hệ thống
        for a in zero:
            self.write(a, [0])
        t0 = time.time()
        self.write_bytes(addr, blob)
        dt = time.time() - t0
        log(f"đã ghi {len(blob)} byte vào {addr:#010x} trong {dt:.2f} s")
        if verify:
            back = self.read_bytes(addr, len(blob))
            if back != blob:
                bad = next(i for i in range(len(blob)) if back[i] != blob[i])
                raise JtagError(f"kiểm lại sai tại +{bad:#x}")
            log("kiểm lại: khớp")
        if run:
            self.write(self.c["SYSCTRL_SCRATCH1"], [entry])
            self.write(self.c["SYSCTRL_SCRATCH0"], [bp.JTAG_HANDOFF])
            self.hold(False)
            log(f"chạy từ {entry:#010x}")


class Console:
    """Đọc bộ đệm vòng jcons (fw/lib/jcons.h): magic, size, wr, buf."""

    def __init__(self, dbg: Dbg, base: int):
        self.d = dbg
        self.base = base
        self.rd = None

    def poll(self) -> bytes:
        magic, size, wr = self.d.read(self.base, 3)
        if magic != JCONS_MAGIC or size == 0:
            return b""
        if self.rd is None:
            self.rd = max(0, wr - size)
        if wr - self.rd > size:
            lost = wr - size - self.rd
            self.rd = wr - size
            prefix = f"\n[mất {lost} byte]\n".encode()
        else:
            prefix = b""
        n = wr - self.rd
        if n <= 0:
            return prefix
        start = self.rd % size
        first = min(n, size - start)
        data = self.d.read_bytes(self.base + 12 + start, first)
        if n > first:
            data += self.d.read_bytes(self.base + 12, n - first)
        self.rd = wr
        return prefix + data


# ----------------------------------------------------------------------------- băm file trên board
HASHBOX_MAGIC = 0x48534148  # bố cục hashbox_t của fw/apps/hash/main.c (word):
# 0 magic, 1 chunk_bytes, 2 seq, 3 ack, 4 len, 5 last, 6 err, 7 hw_cycles, 8 c_cycles, 9 asm_cycles,
# 10 dma_cycles, 11 dma_done, 12.. hw_digest[8], dma_digest[8], c_digest[8], asm_digest[8], 44.. data[]
_BOX_DATA = 4 * 44


def _wait_word(d: Dbg, addr: int, value: int, what: str, timeout: float = 5.0):
    t0 = time.time()
    while d.read(addr)[0] != value:
        if time.time() - t0 > timeout:
            raise JtagError(f"quá thời gian chờ {what}")


def hash_data(d: Dbg, box: int, data: bytes) -> dict:
    """Gửi data theo khối cho ứng dụng hash đang chạy; trả {đường: (digest hex, cycle)} với đường c, asm, cpu, dma.
    Không có "dma" khi file lớn hơn một khối (hoặc rỗng)."""
    _wait_word(d, box, HASHBOX_MAGIC, "ứng dụng hash khởi động")
    _, chunk, seq, ack = d.read(box, 4)
    off = 0
    while True:
        part = data[off:off + chunk]
        off += len(part)
        last = off >= len(data)
        if part:
            d.write_bytes(box + _BOX_DATA, part)
        d.write(box + 16, [len(part), int(last)])
        seq = (seq + 1) & 0xFFFFFFFF
        d.write(box + 8, [seq])
        _wait_word(d, box + 12, seq, "kit băm xong khối")
        if last:
            break
    w = d.read(box + 24, 38)
    if w[0]:
        raise JtagError(f"bộ tăng tốc báo lỗi hoặc không trả kết quả (err = {w[0]:#x}; bit 0 CPU nạp, bit 1 DMA)")
    dig = ["".join(f"{x:08x}" for x in w[6 + 8 * i:14 + 8 * i]) for i in range(4)]
    res = {"c": (dig[2], w[2]), "asm": (dig[3], w[3]), "cpu": (dig[0], w[1])}
    if w[5]:
        res["dma"] = (dig[1], w[4])
    return res


HASH_PATHS = (("c", "phần mềm C        "), ("asm", "phần mềm assembly "),
              ("cpu", "phần cứng, CPU nạp"), ("dma", "phần cứng, DMA    "))


def print_hash(name, data: bytes, r: dict, out=None):
    """In bảng kết quả; "lần" là số lần nhanh hơn bản C."""
    pc = hashlib.sha256(data).hexdigest()
    print(f"file : {name} ({len(data)} byte)", file=out)
    print(f"PC   : {pc}", file=out)
    for key, label in HASH_PATHS:
        if key not in r:
            print(f"{label} : không đo (file lớn hơn một khối DMA hoặc rỗng)", file=out)
            continue
        dg, cyc = r[key]
        verdict = "KHỚP" if dg == pc else f"SAI ({dg})"
        print(f"{label} : {verdict}  {cyc:>9} cycle  {cyc / max(len(data), 1):7.1f} cycle/byte  "
              f"{r['c'][1] / max(cyc, 1):5.1f} lần", file=out)


# ----------------------------------------------------------------------------- dòng lệnh
def _int(s: str) -> int:
    return int(s, 0)


def _jcons_addr(elf: Path) -> int:
    from elfimage import symbol_address

    a = symbol_address(elf, "jcons")
    if a is None:
        raise JtagError(f"{elf}: không có ký hiệu jcons (dựng firmware với CONSOLE=jtag, không strip)")
    return a


def _watch(con: Console, seconds: float, out=sys.stdout):
    t_end = time.time() + seconds if seconds > 0 else None
    while t_end is None or time.time() < t_end:
        data = con.poll()
        if data:
            out.write(data.decode("utf-8", "replace"))
            out.flush()
        else:
            time.sleep(0.05)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--model", action="store_true", help="dùng mô hình Python thay cho board")
    ap.add_argument("--cable", type=int, default=0, help="chỉ số cáp JTAG (jtagconfig)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("idcode")
    r = sub.add_parser("rd"); r.add_argument("addr", type=_int); r.add_argument("count", type=_int, nargs="?", default=1)
    w = sub.add_parser("wr"); w.add_argument("addr", type=_int); w.add_argument("val", type=_int)
    ld = sub.add_parser("load"); ld.add_argument("file", type=Path)
    ld.add_argument("--addr", type=_int); ld.add_argument("--entry", type=_int)
    ld.add_argument("--no-run", action="store_true"); ld.add_argument("--no-verify", action="store_true")
    ld.add_argument("--console", type=float, default=0, metavar="S", help="sau khi chạy, xem console S giây (ELF)")
    co = sub.add_parser("console"); co.add_argument("--elf", type=Path, required=True)
    co.add_argument("--seconds", type=float, default=0, help="0 = tới khi Ctrl-C")
    hs = sub.add_parser("hash", help="băm một file trên board (phần cứng và phần mềm), so với PC")
    hs.add_argument("file", type=Path)
    hs.add_argument("--elf", type=Path, default=ROOT / "build" / "fw_40000000hz" / "hash.elf")
    rs = sub.add_parser("reset"); rs.add_argument("--hold", action="store_true")
    a = ap.parse_args(argv)

    t = ModelTransport() if a.model else StpTransport(a.cable)
    try:
        d = Dbg(t)
        if a.cmd == "idcode":
            print(f"IDCODE   = {d.idcode():#010x}")
            d.activate()
            print(f"dmstatus = {d.rd_dm(DMSTATUS):#010x}")
            print(f"SYSCTRL  = {d.read(d.c['SYSCTRL_ID'])[0]:#010x}")
            return 0
        d.activate()
        if a.cmd == "rd":
            for i, v in enumerate(d.read(a.addr, a.count)):
                print(f"{a.addr + 4 * i:#010x}: {v:#010x}")
        elif a.cmd == "wr":
            d.write(a.addr, [a.val])
        elif a.cmd == "reset":
            if a.hold:
                d.hold(True)
            d.ndmreset()
        elif a.cmd == "load":
            from boot_tool import read_image

            blob, addr, entry = read_image(a.file, a.addr, a.entry)
            d.load(blob, addr, entry, run=not a.no_run, verify=not a.no_verify)
            if a.console and a.file.suffix == ".elf":
                _watch(Console(d, _jcons_addr(a.file)), a.console)
        elif a.cmd == "hash":
            from boot_tool import read_image
            from elfimage import symbol_address

            data = a.file.read_bytes()
            box = symbol_address(a.elf, "hashbox")
            if box is None:
                raise JtagError(f"{a.elf}: không có ký hiệu hashbox")
            blob, addr, entry = read_image(a.elf, None, None)
            d.load(blob, addr, entry, log=lambda *_: None, zero=(box,))  # xóa magic của lần chạy trước
            r = hash_data(d, box, data)
            pc = hashlib.sha256(data).hexdigest()
            print_hash(a.file, data, r)
            return 0 if all(dg == hashlib.sha256(data).hexdigest() for dg, _ in r.values()) else 1
        elif a.cmd == "console":
            try:
                _watch(Console(d, _jcons_addr(a.elf)), a.seconds)
            except KeyboardInterrupt:
                pass
        return 0
    except JtagError as exc:
        print(f"lỗi: {exc}", file=sys.stderr)
        return 1
    finally:
        t.close()


if __name__ == "__main__":
    sys.exit(main())
