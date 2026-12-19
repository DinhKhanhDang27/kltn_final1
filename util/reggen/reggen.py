#!/usr/bin/env python3
"""reggen — sinh khối thanh ghi từ rtl/<ip>/<ip>_regs.yml (D25, D33, D105). Mọi đầu ra đều được SINH RA, không sửa tay.

Đầu ra (RTL cạnh file nguồn, phần còn lại dưới gốc repo hoặc --outdir):
  rtl/<ip>/<ip>_reg_pkg.sv   kiểu <ip>_reg2hw_t / <ip>_hw2reg_t, hằng offset
  rtl/<ip>/<ip>_reg_top.sv   APB4 Completer (apb_pkg::apb_req_t/apb_rsp_t), 0 wait state
  sw/include/<ip>_regs.h     offset, mask, shift cho firmware
  docs/ip/<ip>/<ip>_spec.md  bảng thanh ghi được ghi vào giữa hai dấu mốc
                        <!-- BEGIN GENERATED: regs --> … <!-- END GENERATED: regs -->

Hành vi APB của <ip>_reg_top:
  - PREADY = 1 (không wait state); mọi giao dịch xong ở pha access.
  - PSLVERR = 1 khi: địa chỉ không có thanh ghi, PADDR[1:0] != 0, hoặc ghi với PSTRB != 4'b1111.
    Giao dịch lỗi không thay đổi thanh ghi, đọc ra 0.
  - Kiểu truy cập field:
      rw  : đọc/ghi; reg2hw.<reg>_<field> = giá trị
      ro  : đọc giá trị phần cứng hw2reg.<reg>_<field>; ghi bị bỏ qua (không lỗi)
      wo  : ghi lưu giá trị + xung reg2hw.<reg>_<field>_qe (cùng cycle giá trị mới có hiệu lực); đọc ra 0
      w1c : hw2reg.<reg>_<field>_set đặt bit; ghi 1 xóa bit; set thắng nếu trùng cycle; reg2hw = giá trị
            tùy chọn hw_clr: true → thêm hw2reg.<reg>_<field>_hwclr (phần cứng xóa bit, set vẫn thắng)
      w1p : ghi 1 tạo xung 1 cycle ở reg2hw.<reg>_<field>; đọc ra 0
  - hw_re: xung reg2hw.<reg>_re 1 cycle sau lần đọc hợp lệ (dữ liệu đọc là giá trị TRƯỚC xung, vd. pop FIFO).

Dùng:
  reggen.py gen  <regs.yml> [--outdir ROOT]   sinh file (ROOT thay gốc repo cho header C và spec)
  reggen.py tbw  <regs.yml> --outdir DIR      sinh thêm wrapper cổng phẳng + layout JSON (chỉ cho testbench)
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

import jsonschema
import yaml

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SCHEMA = json.loads((HERE / "regs_schema.json").read_text(encoding="utf-8"))
BEGIN, END = "<!-- BEGIN GENERATED: regs -->", "<!-- END GENERATED: regs -->"


class ReggenError(Exception):
    pass


@dataclass
class Field:
    name: str
    msb: int
    lsb: int
    access: str
    reset: int
    desc: str
    hw_clr: bool = False

    @property
    def width(self) -> int:
        return self.msb - self.lsb + 1


@dataclass
class Reg:
    name: str
    offset: int
    desc: str
    hw_re: bool
    fields: list[Field] = field(default_factory=list)


@dataclass
class Model:
    name: str
    addr_width: int
    regs: list[Reg]
    src: str = ""

    @property
    def NAME(self) -> str:
        return self.name.upper()


# ----------------------------------------------------------------------------- nạp và kiểm
def load(path: Path) -> Model:
    data = yaml.safe_load(Path(path).read_text(encoding="utf-8"))
    errs = [f"{'/'.join(map(str, e.path)) or '(gốc)'}: {e.message}"
            for e in jsonschema.Draft202012Validator(SCHEMA).iter_errors(data)]
    if errs:
        raise ReggenError("schema: " + "; ".join(errs))
    m = Model(name=data["name"], addr_width=data["addr_width"], regs=[], src=str(path))
    names, offsets = set(), set()
    for r in data["registers"]:
        if r["name"] in names:
            raise ReggenError(f"thanh ghi '{r['name']}' khai báo 2 lần")
        if r["offset"] in offsets:
            raise ReggenError(f"offset 0x{r['offset']:x} của '{r['name']}' trùng thanh ghi khác")
        if r["offset"] >= (1 << m.addr_width):
            raise ReggenError(f"offset 0x{r['offset']:x} của '{r['name']}' vượt cửa sổ 2^{m.addr_width}")
        names.add(r["name"]); offsets.add(r["offset"])
        reg = Reg(r["name"], r["offset"], r["desc"], bool(r.get("hw_re", False)))
        used = 0
        fnames = set()
        for f in r["fields"]:
            parts = [int(x) for x in f["bits"].split(":")]
            msb, lsb = (parts[0], parts[-1])
            if msb < lsb:
                raise ReggenError(f"{r['name']}.{f['name']}: bits phải viết msb:lsb")
            mask = ((1 << (msb - lsb + 1)) - 1) << lsb
            if used & mask:
                raise ReggenError(f"{r['name']}.{f['name']}: chồng bit với field khác")
            if f["name"] in fnames:
                raise ReggenError(f"{r['name']}.{f['name']}: tên field trùng")
            used |= mask; fnames.add(f["name"])
            fd = Field(f["name"], msb, lsb, f["access"], int(f.get("reset", 0)), f["desc"],
                       bool(f.get("hw_clr", False)))
            if fd.hw_clr and fd.access != "w1c":
                raise ReggenError(f"{r['name']}.{f['name']}: hw_clr chỉ dùng được với field w1c")
            if fd.reset >= (1 << fd.width):
                raise ReggenError(f"{r['name']}.{f['name']}: reset 0x{fd.reset:x} không vừa {fd.width} bit")
            if fd.access in ("wo", "w1p") and fd.reset != 0:
                raise ReggenError(f"{r['name']}.{f['name']}: field {fd.access} phải reset về 0")
            if fd.access == "ro" and fd.reset != 0:
                raise ReggenError(f"{r['name']}.{f['name']}: field ro không có thanh ghi, reset phải là 0")
            reg.fields.append(fd)
        reg.fields.sort(key=lambda x: x.lsb)
        m.regs.append(reg)
    m.regs.sort(key=lambda x: x.offset)
    return m


# ----------------------------------------------------------------------------- thành viên struct
def reg2hw_members(m: Model) -> list[tuple[str, int, str]]:
    out = []
    for r in m.regs:
        rl = r.name.lower()
        for f in r.fields:
            n = f"{rl}_{f.name}"
            if f.access in ("rw", "w1c", "w1p"):
                out.append((n, f.width, f"{r.name}.{f.name} ({f.access})"))
            elif f.access == "wo":
                out.append((n, f.width, f"{r.name}.{f.name} (wo, giá trị vừa ghi)"))
                out.append((f"{n}_qe", 1, f"{r.name}.{f.name}: xung khi được ghi"))
        if r.hw_re:
            out.append((f"{rl}_re", 1, f"{r.name}: xung 1 cycle sau lần đọc"))
    return out


def hw2reg_members(m: Model) -> list[tuple[str, int, str]]:
    out = []
    for r in m.regs:
        rl = r.name.lower()
        for f in r.fields:
            if f.access == "ro":
                out.append((f"{rl}_{f.name}", f.width, f"{r.name}.{f.name} (ro)"))
            elif f.access == "w1c":
                out.append((f"{rl}_{f.name}_set", f.width, f"{r.name}.{f.name}: phần cứng đặt bit"))
                if f.hw_clr:
                    out.append((f"{rl}_{f.name}_hwclr", f.width, f"{r.name}.{f.name}: phần cứng xóa bit"))
    return out


def _struct(name: str, members: list[tuple[str, int, str]]) -> str:
    if not members:                       # SystemVerilog không cho struct rỗng
        members = [("unused", 1, "không có thành viên")]
    lines = [f"  typedef struct packed {{"]
    for n, w, c in members:
        rng = f"[{w - 1}:0] " if w > 1 else ""
        lines.append(f"    logic {rng}{n};  // {c}")
    lines.append(f"  }} {name};")
    return "\n".join(lines)


def header_comment(m: Model, what: str) -> str:
    src = Path(m.src).resolve()
    rel = src.relative_to(REPO) if src.is_relative_to(REPO) else src.name
    return (f"// GENERATED by util/reggen/reggen.py from {rel} — DO NOT EDIT\n"
            f"// {what}\n")


# ----------------------------------------------------------------------------- SystemVerilog
def gen_pkg(m: Model) -> str:
    aw = m.addr_width
    offs = "\n".join(f"  localparam logic [{aw - 1}:0] {m.NAME}_{r.name}_OFFSET = {aw}'h{r.offset:x};"
                     for r in m.regs)
    return f"""{header_comment(m, f"Kiểu và hằng của khối thanh ghi {m.name} (D25, D33).")}
package {m.name}_reg_pkg;

  localparam int unsigned {m.NAME}_ADDR_WIDTH = {aw};

{offs}

  // Phần mềm → phần cứng
{_struct(f"{m.name}_reg2hw_t", reg2hw_members(m))}

  // Phần cứng → phần mềm
{_struct(f"{m.name}_hw2reg_t", hw2reg_members(m))}

endpackage
"""


def gen_top(m: Model) -> str:
    aw = m.addr_width
    P = f"{m.name}_reg_pkg"
    body = []
    for r in m.regs:
        rl = r.name.lower()
        body.append(f"  // ---- {r.name} (0x{r.offset:03x}): {r.desc}")
        writable = any(f.access != "ro" for f in r.fields)
        body.append(f"  logic hit_{rl};")
        body.append(f"  assign hit_{rl} = (addr == {m.NAME}_{r.name}_OFFSET);")
        if writable:                      # chỉ sinh tín hiệu thật sự được dùng (lint -Wall sạch)
            body.append(f"  logic we_{rl};")
            body.append(f"  assign we_{rl} = wr_ok & hit_{rl};")
        if r.hw_re:
            body.append(f"  logic re_{rl};")
            body.append(f"  assign re_{rl} = rd_ok & hit_{rl};")
        for f in r.fields:
            n = f"{rl}_{f.name}"
            sl = f"[{f.msb}:{f.lsb}]" if f.width > 1 else f"[{f.lsb}]"
            rw = f"[{f.width - 1}:0] " if f.width > 1 else ""
            rv = f"{f.width}'h{f.reset:x}"
            if f.access == "rw":
                body += [f"  logic {rw}{n}_q;",
                         f"  always_ff @(posedge clk_i or negedge rst_ni) begin",
                         f"    if (!rst_ni) {n}_q <= {rv};",
                         f"    else if (we_{rl}) {n}_q <= wdata{sl};",
                         f"  end",
                         f"  assign reg2hw_o.{n} = {n}_q;"]
            elif f.access == "wo":
                body += [f"  logic {rw}{n}_q;",
                         f"  logic {n}_qe_q;",
                         f"  always_ff @(posedge clk_i or negedge rst_ni) begin",
                         f"    if (!rst_ni) begin",
                         f"      {n}_q    <= {rv};",
                         f"      {n}_qe_q <= 1'b0;",
                         f"    end else begin",
                         f"      {n}_qe_q <= we_{rl};",
                         f"      if (we_{rl}) {n}_q <= wdata{sl};",
                         f"    end",
                         f"  end",
                         f"  assign reg2hw_o.{n}    = {n}_q;",
                         f"  assign reg2hw_o.{n}_qe = {n}_qe_q;"]
            elif f.access == "w1c":
                body += [f"  logic {rw}{n}_q, {n}_d, {n}_clr;",
                         f"  assign {n}_clr = {{{f.width}{{we_{rl}}}}} & wdata{sl};",
                         f"  // set của phần cứng thắng lệnh xóa cùng cycle (không mất sự kiện)",
                         (f"  assign {n}_d = ({n}_q & ~{n}_clr &\n      ~hw2reg_i.{n}_hwclr) |" if f.hw_clr
                          else f"  assign {n}_d = ({n}_q & ~{n}_clr) |"),
                         f"      hw2reg_i.{n}_set;",
                         f"  always_ff @(posedge clk_i or negedge rst_ni) begin",
                         f"    if (!rst_ni) {n}_q <= {rv};",
                         f"    else {n}_q <= {n}_d;",
                         f"  end",
                         f"  assign reg2hw_o.{n} = {n}_q;"]
            elif f.access == "w1p":
                body += [f"  logic {rw}{n}_q;",
                         f"  always_ff @(posedge clk_i or negedge rst_ni) begin",
                         f"    if (!rst_ni) {n}_q <= {rv};",
                         f"    else {n}_q <= {{{f.width}{{we_{rl}}}}} & wdata{sl};",
                         f"  end",
                         f"  assign reg2hw_o.{n} = {n}_q;"]
        if r.hw_re:
            body += [f"  logic {rl}_re_q;",
                     f"  always_ff @(posedge clk_i or negedge rst_ni) begin",
                     f"    if (!rst_ni) {rl}_re_q <= 1'b0;",
                     f"    else {rl}_re_q <= re_{rl};",
                     f"  end",
                     f"  assign reg2hw_o.{rl}_re = {rl}_re_q;"]
        body.append("")
    # dữ liệu đọc
    rd = ["  always_comb begin", "    rdata = '0;", "    unique case (1'b1)"]
    for r in m.regs:
        rl = r.name.lower()
        parts = []
        for f in r.fields:
            sl = f"[{f.msb}:{f.lsb}]" if f.width > 1 else f"[{f.lsb}]"
            n = f"{rl}_{f.name}"
            if f.access in ("rw", "w1c"):
                parts.append(f"rdata{sl} = {n}_q;")
            elif f.access == "ro":
                parts.append(f"rdata{sl} = hw2reg_i.{n};")
        if parts:
            rd.append(f"      hit_{rl}: begin")
            rd += [f"        {p}" for p in parts]
            rd.append("      end")
        else:
            rd.append(f"      hit_{rl}: rdata = '0;  // chỉ có field ghi")
    rd += ["      default: rdata = '0;", "    endcase", "  end"]
    any_hit = " |\n      ".join(f"hit_{r.name.lower()}" for r in m.regs)  # xuống dòng để không vượt 100 cột
    tie_set = ""
    if not hw2reg_members(m):
        tie_set = "  // hw2reg không có thành viên thật\n  logic unused_hw2reg;\n  assign unused_hw2reg = ^hw2reg_i;\n"
    if not reg2hw_members(m):
        tie_set += "  assign reg2hw_o = '0;\n"
    return f"""{header_comment(m, f"Khối thanh ghi APB4 Completer của {m.name} (D33). Hành vi: xem util/reggen/reggen.py.")}
module {m.name}_reg_top
  import {P}::*;
(
  input  logic clk_i,
  input  logic rst_ni,

  input  apb_pkg::apb_req_t apb_req_i,
  output apb_pkg::apb_rsp_t apb_rsp_o,

  output {m.name}_reg2hw_t reg2hw_o,
  input  {m.name}_hw2reg_t hw2reg_i
);

  logic [{m.NAME}_ADDR_WIDTH-1:0] addr;
  logic [31:0] wdata, rdata;
  logic access, full_strb, addr_hit, err, wr_ok, rd_ok;

  assign addr      = apb_req_i.paddr[{m.NAME}_ADDR_WIDTH-1:0];
  assign wdata     = apb_req_i.pwdata;
  assign access    = apb_req_i.psel & apb_req_i.penable;
  assign full_strb = (apb_req_i.pstrb == 4'b1111);
  assign err       = access & (~addr_hit | (apb_req_i.pwrite & ~full_strb));
  assign wr_ok     = access & apb_req_i.pwrite & ~err;
  assign rd_ok     = access & ~apb_req_i.pwrite & ~err;

  // Bit không dùng của cổng APB (PPROT, địa chỉ ngoài cửa sổ, ...): Verilator bỏ qua tên *unused*
  logic unused_apb;
  assign unused_apb = ^apb_req_i;
{tie_set}
{chr(10).join(body)}
  assign addr_hit = {any_hit};

{chr(10).join(rd)}

  assign apb_rsp_o.pready  = 1'b1;
  assign apb_rsp_o.prdata  = err ? '0 : rdata;
  assign apb_rsp_o.pslverr = err;

endmodule
"""


def gen_tbw(m: Model) -> str:
    w1 = sum(w for _, w, _ in reg2hw_members(m)) or 1
    w2 = sum(w for _, w, _ in hw2reg_members(m)) or 1
    return f"""// GENERATED by util/reggen/reggen.py (chỉ dùng cho testbench) — DO NOT EDIT
module {m.name}_reg_top_tbw
  import {m.name}_reg_pkg::*;
(
  input  logic clk_i,
  input  logic rst_ni,
  input  logic psel_i,
  input  logic penable_i,
  input  logic pwrite_i,
  input  logic [31:0] paddr_i,
  input  logic [31:0] pwdata_i,
  input  logic [3:0] pstrb_i,
  input  logic [2:0] pprot_i,
  output logic pready_o,
  output logic [31:0] prdata_o,
  output logic pslverr_o,
  output logic [{w1 - 1}:0] reg2hw_o,
  input  logic [{w2 - 1}:0] hw2reg_i
);
  apb_pkg::apb_req_t req;
  apb_pkg::apb_rsp_t rsp;
  {m.name}_reg2hw_t r2h;
  {m.name}_hw2reg_t h2r;
  // gán từng field (Icarus chưa hỗ trợ assignment pattern có tên cho struct)
  assign req.psel    = psel_i;
  assign req.penable = penable_i;
  assign req.pwrite  = pwrite_i;
  assign req.paddr   = paddr_i;
  assign req.pwdata  = pwdata_i;
  assign req.pstrb   = pstrb_i;
  assign req.pprot   = pprot_i;
  assign pready_o  = rsp.pready;
  assign prdata_o  = rsp.prdata;
  assign pslverr_o = rsp.pslverr;
  assign reg2hw_o  = r2h;
  assign h2r       = hw2reg_i;
  {m.name}_reg_top u_dut (
    .clk_i,
    .rst_ni,
    .apb_req_i(req),
    .apb_rsp_o(rsp),
    .reg2hw_o (r2h),
    .hw2reg_i (h2r)
  );
endmodule
"""


def layout(m: Model) -> dict:
    """Vị trí bit của từng thành viên trong struct packed (thành viên đầu ở bit cao nhất)."""
    def pos(members):
        tot = sum(w for _, w, _ in members)
        out, cur = {}, tot
        for n, w, _ in members:
            cur -= w
            out[n] = {"lsb": cur, "width": w}
        return out
    regs = [{"name": r.name, "offset": r.offset, "hw_re": r.hw_re,
             "fields": [{"name": f.name, "msb": f.msb, "lsb": f.lsb, "access": f.access, "reset": f.reset,
                         "hw_clr": f.hw_clr}
                        for f in r.fields]} for r in m.regs]
    return {"name": m.name, "addr_width": m.addr_width, "regs": regs,
            "reg2hw": pos(reg2hw_members(m)), "hw2reg": pos(hw2reg_members(m))}


# ----------------------------------------------------------------------------- C header, Markdown
def gen_header(m: Model) -> str:
    g = f"{m.NAME}_REGS_H"
    out = [f"/* GENERATED by util/reggen/reggen.py from {Path(m.src).name} — DO NOT EDIT */",
           f"#ifndef {g}", f"#define {g}", ""]
    for r in m.regs:
        out.append(f"/* {r.name}: {r.desc} */")
        out.append(f"#define {m.NAME}_{r.name}_OFFSET 0x{r.offset:03x}u")
        for f in r.fields:
            mask = ((1 << f.width) - 1) << f.lsb
            out.append(f"#define {m.NAME}_{r.name}_{f.name.upper()}_SHIFT {f.lsb}u")
            out.append(f"#define {m.NAME}_{r.name}_{f.name.upper()}_MASK  0x{mask:08x}u")
        out.append("")
    out.append(f"#endif /* {g} */")
    return "\n".join(out) + "\n"


def gen_md(m: Model) -> str:
    acc = {"rw": "RW", "ro": "RO", "wo": "WO", "w1c": "W1C", "w1p": "W1P"}
    out = [BEGIN, f"*Bảng sinh tự động từ `rtl/{m.name}/{m.name}_regs.yml` bởi `util/reggen/reggen.py` — không sửa tay.*", "",
           "| Offset | Thanh ghi | Mô tả |", "|---|---|---|"]
    out += [f"| `0x{r.offset:03x}` | `{r.name}` | {r.desc}{' (đọc tạo xung `_re`)' if r.hw_re else ''} |" for r in m.regs]
    out += ["", "| Thanh ghi | Field | Bit | Quyền | Reset | Mô tả |", "|---|---|---|---|---|---|"]
    for r in m.regs:
        for f in sorted(r.fields, key=lambda x: -x.msb):
            bits = f"{f.msb}:{f.lsb}" if f.width > 1 else f"{f.lsb}"
            out.append(f"| `{r.name}` | `{f.name}` | {bits} | {acc[f.access]} | `0x{f.reset:x}` | {f.desc} |")
    out.append(END)
    return "\n".join(out)


def splice_md(text: str, table: str) -> str:
    if BEGIN not in text or END not in text:
        raise ReggenError(f"file spec thiếu dấu mốc {BEGIN} … {END}")
    a, rest = text.split(BEGIN, 1)
    _, b = rest.split(END, 1)
    return a + table + b


# ----------------------------------------------------------------------------- định dạng, ghi file
def verible_format(sv: str) -> str:
    vf = shutil.which("verible-verilog-format") or next(iter(sorted(Path.home().glob(
        "tools/verible*/bin/verible-verilog-format"))), None)
    if not vf:
        raise ReggenError("không tìm thấy verible-verilog-format")
    r = subprocess.run([str(vf), "-"], input=sv, capture_output=True, text=True)
    if r.returncode != 0:
        raise ReggenError(f"verible-verilog-format lỗi:\n{r.stderr[:2000]}")
    return r.stdout


def outputs(regs_yml: Path, root: Path | None = None) -> dict[Path, str]:
    """Mọi file sinh ra cho một IP: {đường dẫn: nội dung}. File RTL nằm cạnh regs_yml; header C và bảng trong
    spec nằm dưới `root` (gốc repo): sw/include/<ip>_regs.h, docs/ip/<ip>/<ip>_spec.md."""
    m = load(regs_yml)
    rtl = Path(regs_yml).resolve().parent
    root = Path(root) if root else REPO
    out = {rtl / f"{m.name}_reg_pkg.sv": verible_format(gen_pkg(m)),
           rtl / f"{m.name}_reg_top.sv": verible_format(gen_top(m)),
           root / "sw" / "include" / f"{m.name}_regs.h": gen_header(m)}
    spec = root / "docs" / "ip" / m.name / f"{m.name}_spec.md"
    if spec.is_file() and BEGIN in spec.read_text(encoding="utf-8"):
        out[spec] = splice_md(spec.read_text(encoding="utf-8"), gen_md(m))
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=["gen", "tbw"])
    ap.add_argument("regs")
    ap.add_argument("--outdir", type=Path)
    a = ap.parse_args(argv)
    try:
        regs = Path(a.regs)
        if a.cmd == "gen":
            for p, txt in outputs(regs, a.outdir).items():
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(txt, encoding="utf-8")
                print(f"wrote {p}")
        else:
            m = load(regs)
            od = a.outdir or Path(".")
            od.mkdir(parents=True, exist_ok=True)
            (od / f"{m.name}_reg_pkg.sv").write_text(verible_format(gen_pkg(m)))
            (od / f"{m.name}_reg_top.sv").write_text(verible_format(gen_top(m)))
            (od / f"{m.name}_reg_top_tbw.sv").write_text(verible_format(gen_tbw(m)))
            (od / f"{m.name}_layout.json").write_text(json.dumps(layout(m), indent=2))
            print(f"wrote testbench files to {od}")
    except ReggenError as e:
        print(f"reggen: lỗi: {e}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
