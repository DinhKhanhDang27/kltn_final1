"""Test cho reggen (CLAUDE.md, quy tắc hạ tầng 11). Chạy: python -m pytest util/reggen -q

- Unit test: generator từ chối mô tả sai.
- Test RTL: sinh khối thanh ghi từ tests/demo_regs.yml, chạy testbench cocotb tb/test_reg_top.py trên Icarus
  và Verilator (9 test: reset, rw, wo/_qe, w1c, w1c hw_clr, w1p, _re, PSLVERR, 2000 thao tác ngẫu nhiên so với mô hình).
"""
import os
import sys
from pathlib import Path

import pytest
import yaml

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import reggen  # noqa: E402

DEMO = HERE / "tests" / "demo_regs.yml"
APB_PKG = HERE.parents[1] / "hw" / "prim" / "apb_pkg" / "rtl" / "apb_pkg.sv"


def write_yml(tmp_path, regs, **top):
    d = {"name": "t", "bus": "apb4", "addr_width": 8, "registers": regs}
    d.update(top)
    p = tmp_path / "t_regs.yml"
    p.write_text(yaml.safe_dump(d, allow_unicode=True))
    return p


def reg(name="A", offset=0, fields=None, **kw):
    r = {"name": name, "offset": offset, "desc": "mô tả",
         "fields": fields or [{"name": "v", "bits": "31:0", "access": "rw", "desc": "giá trị"}]}
    r.update(kw)
    return r


def fld(name="v", bits="31:0", access="rw", **kw):
    f = {"name": name, "bits": bits, "access": access, "desc": "mô tả"}
    f.update(kw)
    return f


@pytest.mark.parametrize("regs,msg", [
    ([reg("A", 0), reg("B", 0)], "trùng"),
    ([reg("A", 0), reg("A", 4)], "2 lần"),
    ([reg("A", 0x100)], "vượt cửa sổ"),
    ([reg("A", 0, [fld("x", "7:0"), fld("y", "3:3")])], "chồng bit"),
    ([reg("A", 0, [fld("x", "3:0", reset=0x10)])], "không vừa"),
    ([reg("A", 0, [fld("x", "0", "wo", reset=1)])], "reset về 0"),
    ([reg("A", 0, [fld("x", "0", "ro", reset=1)])], "reset phải là 0"),
    ([reg("A", 0, [fld("x", "3:7")])], "msb:lsb"),
    ([reg("A", 0, [fld("x", "0", "rx")])], "schema"),
    ([reg("A", 2)], "schema"),                       # offset không chia hết cho 4
    ([reg("a", 0)], "schema"),                       # tên thanh ghi phải viết hoa
    ([reg("A", 0, [fld("x", "0", "rw", hw_clr=True)])], "hw_clr chỉ dùng"),
])
def test_rejects_bad_description(tmp_path, regs, msg):
    with pytest.raises(reggen.ReggenError, match=msg):
        reggen.load(write_yml(tmp_path, regs))


def test_header_and_markdown():
    m = reggen.load(DEMO)
    h = reggen.gen_header(m)
    assert "#define DEMO_CTRL_OFFSET 0x004u" in h
    assert "#define DEMO_CTRL_MODE_SHIFT 4u" in h and "#define DEMO_CTRL_MODE_MASK  0x00000030u" in h
    md = reggen.gen_md(m)
    assert md.startswith(reggen.BEGIN) and md.endswith(reggen.END)
    assert "| `CTRL` | `cfg` | 31:24 | RW | `0xa5` |" in md
    spec = f"đầu\n{reggen.BEGIN}\ncũ\n{reggen.END}\ncuối"
    assert reggen.splice_md(spec, md) == f"đầu\n{md}\ncuối"


def test_layout_positions_cover_struct():
    lay = reggen.layout(reggen.load(DEMO))
    for side in ("reg2hw", "hw2reg"):
        bits = sorted((v["lsb"], v["width"]) for v in lay[side].values())
        cur = 0
        for lsb, w in bits:                          # không chồng, không hở
            assert lsb == cur
            cur += w


# Mẫu + mọi file thanh ghi thật của các IP trong repo (đầu ra sinh tự động của IP thật cũng phải được kiểm)
REAL_YMLS = sorted((HERE.parents[1] / "hw").glob("*/*/data/*_regs.yml"))


@pytest.mark.parametrize("yml", [DEMO] + REAL_YMLS, ids=lambda p: p.stem)
@pytest.mark.parametrize("sim", ["icarus", "verilator"])
def test_generated_rtl(tmp_path, sim, yml):
    run_rtl_bench(tmp_path, sim, yml, demo=(yml == DEMO))


def run_rtl_bench(tmp_path, sim, yml, demo):
    from cocotb_tools.runner import get_runner
    name = reggen.load(yml).name
    out = tmp_path / "gen"
    assert reggen.main(["tbw", str(yml), "--outdir", str(out)]) == 0
    srcs = [APB_PKG, out / f"{name}_reg_pkg.sv", out / f"{name}_reg_top.sv", out / f"{name}_reg_top_tbw.sv"]
    r = get_runner(sim)
    r.build(sources=srcs, hdl_toplevel=f"{name}_reg_top_tbw", build_dir=tmp_path / "b", timescale=("1ns", "1ps"),
            build_args=["-Wall", "-Wno-UNUSEDSIGNAL"] if sim == "verilator" else [], always=True)
    xml = tmp_path / "b" / "results.xml"
    os.environ["PYTHONPATH"] = os.pathsep.join([str(HERE / "tb"), os.environ.get("PYTHONPATH", "")])
    sys.path.insert(0, str(HERE / "tb"))
    try:
        r.test(test_module="test_reg_top", hdl_toplevel=f"{name}_reg_top_tbw", build_dir=tmp_path / "b",
               test_dir=tmp_path / "b", results_xml=xml,
               extra_env={"REGGEN_LAYOUT": str(out / f"{name}_layout.json"),
                          "REGGEN_DEMO": "1" if demo else "0"})
    except Exception:
        pass
    import xml.etree.ElementTree as ET
    cases = list(ET.parse(xml).getroot().iter("testcase"))
    failed = [c.get("name") for c in cases if c.find("failure") is not None or c.find("error") is not None]
    assert len(cases) == 9 and not failed, f"{sim}/{name}: test FAIL {failed}"


def test_many_registers_keep_lines_within_100_columns(tmp_path):
    """Nhiều thanh ghi: biểu thức addr_hit từng thành một dòng 495 ký tự (vi phạm giới hạn 100 cột)."""
    regs = [reg(f"R{i}", offset=4 * i) for i in range(40)]
    out = reggen.outputs(write_yml(tmp_path, regs), tmp_path)
    for path, text in out.items():
        if path.suffix == ".sv":
            long = [ln for ln in text.splitlines() if len(ln) > 100]
            assert not long, f"{path.name}: dòng dài {len(long[0])} ký tự: {long[0][:60]}..."



def test_ip_without_hw_re_register_passes_rtl_bench(tmp_path):
    """IP thật không bắt buộc có thanh ghi hw_re (SYSCTRL, GPIO có thể không dùng); chỉ file mẫu bắt buộc."""
    regs = [reg("A", offset=0), reg("B", offset=4)]
    yml = write_yml(tmp_path, regs)
    run_rtl_bench(tmp_path / "run", "icarus", yml, demo=False)
