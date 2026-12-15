"""Test của util/dvgen/axi_tb_wrap.py (CLAUDE.md quy tắc 11): file sinh ra khớp nguồn và đủ cổng."""
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import axi_tb_wrap  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TB = ROOT / "hw/ip/axi_xbar/dv/axi_xbar_tb.sv"


def test_committed_wrapper_matches_generator():
    assert TB.read_text(encoding="utf-8") == axi_tb_wrap.render(8, 16), "chạy: util/dvgen/axi_tb_wrap.py --out " + str(TB)


def test_first_line_is_generated_header():
    assert axi_tb_wrap.gen(2, 2).splitlines()[0] == axi_tb_wrap.HEADER


def test_port_counts_scale_with_size():
    # mỗi bộ cổng AXI4 phía master có 5 kênh: aw 8 + w 3 + b 2 + ar 8 + r 4 trường, mỗi kênh thêm valid/ready
    per_set = (8 + 3 + 2 + 8 + 4) + 2 * 5
    for m, s in [(1, 1), (3, 5), (8, 16)]:
        text = axi_tb_wrap.gen(m, s)
        ports = re.findall(r"^    (?:input|output) logic .*?\b([sm]\d+_axi_\w+)", text, flags=re.M)
        assert len(ports) == (m + s) * per_set
        assert len(set(ports)) == len(ports)          # không trùng tên


def test_check_mode_detects_drift(tmp_path):
    f = tmp_path / "tb.sv"
    out = subprocess.run([sys.executable, str(Path(axi_tb_wrap.__file__)), "--max-masters", "2", "--max-slaves", "2",
                          "--out", str(f)], capture_output=True, text=True)
    assert out.returncode == 0
    args = [sys.executable, str(Path(axi_tb_wrap.__file__)), "--max-masters", "2", "--max-slaves", "2", "--check", str(f)]
    assert subprocess.run(args).returncode == 0
    f.write_text(f.read_text(encoding="utf-8") + "// sửa tay\n", encoding="utf-8")
    assert subprocess.run(args, capture_output=True).returncode == 1
