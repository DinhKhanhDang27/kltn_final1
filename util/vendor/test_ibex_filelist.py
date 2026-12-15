"""Test của util/vendor/ibex_filelist.py (CLAUDE.md quy tắc 11): ánh xạ file chép của fusesoc về cây vendor."""
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ibex_filelist as ifl  # noqa: E402


def make_tree(tmp_path):
    repo = tmp_path / "repo"
    (repo / "hw/vendor/ibex/rtl").mkdir(parents=True)
    (repo / "hw/vendor/ibex/vendor/prim/rtl").mkdir(parents=True)
    (repo / "hw/vendor/ibex/vendor/prim/rtl/prim_x.sv").write_text("module prim_x; endmodule\n")
    (repo / "hw/vendor/ibex/vendor/prim_generic/rtl").mkdir(parents=True)
    (repo / "hw/vendor/ibex/vendor/prim_generic/rtl/prim_x.sv").write_text("module prim_x; /* generic */ endmodule\n")
    (repo / "hw/vendor/ibex/rtl/ibex_a.sv").write_text("module ibex_a; endmodule\n")
    (repo / "hw/vendor/ibex/rtl/inc.svh").write_text("`define A 1\n")
    work = tmp_path / "work"
    (work / "src/core_a/rtl").mkdir(parents=True)
    (work / "src/core_a/rtl/ibex_a.sv").write_text("module ibex_a; endmodule\n")
    (work / "src/core_a/rtl/inc.svh").write_text("`define A 1\n")
    (work / "src/core_p/rtl").mkdir(parents=True)
    (work / "src/core_p/rtl/prim_x.sv").write_text("module prim_x; /* generic */ endmodule\n")
    vc = work / "t.vc"
    vc.write_text("--Mdir .\n+incdir+src/core_a/rtl\n-CFLAGS -Isrc/core_a/rtl\nsrc/core_p/rtl/prim_x.sv\n"
                  "src/core_a/rtl/ibex_a.sv\nsrc/core_a/lint/x.vlt\n")
    return repo, work, vc


def test_map_uses_content_not_just_name(tmp_path):
    repo, work, _ = make_tree(tmp_path)
    idx = ifl.index_tree(repo / "hw/vendor/ibex")
    got = ifl.map_to_vendor(work / "src/core_p/rtl/prim_x.sv", idx)
    assert got == repo / "hw/vendor/ibex/vendor/prim_generic/rtl/prim_x.sv"      # không nhầm bản prim/ cùng tên


def test_unknown_file_is_an_error(tmp_path):
    repo, work, _ = make_tree(tmp_path)
    (work / "src/core_p/rtl/other.sv").write_text("module other; endmodule\n")
    with pytest.raises(SystemExit):
        ifl.map_to_vendor(work / "src/core_p/rtl/other.sv", ifl.index_tree(repo / "hw/vendor/ibex"))


def test_build_lists_order_incdirs_and_relative_paths(tmp_path):
    repo, work, vc = make_tree(tmp_path)
    incs, files = ifl.build_lists(vc, work, ifl.index_tree(repo / "hw/vendor/ibex"), repo=repo)
    assert files == ["hw/vendor/ibex/vendor/prim_generic/rtl/prim_x.sv", "hw/vendor/ibex/rtl/ibex_a.sv"]
    assert incs == ["hw/vendor/ibex/rtl"]


def test_render_has_generated_header_first():
    text = ifl.render(["a"], ["b.sv"])
    assert text.splitlines()[0] == ifl.HEADER and "+incdir+a" in text and text.endswith("b.sv\n")


def test_committed_vendor_list_is_consistent():
    """Kiểm rẻ cho make check: file danh sách Ibex đã commit có header GENERATED và mọi file/incdir trong đó còn tồn tại.
    So khớp đầy đủ với fusesoc (chậm, cần fusesoc): python3 util/vendor/ibex_filelist.py --check <file>."""
    f = ifl.REPO / "hw" / "ip" / "ibex_wrapper" / "ibex_vendor.f"
    lines = f.read_text(encoding="utf-8").splitlines()
    assert lines[0] == ifl.HEADER
    for line in lines[1:]:
        if line.startswith("//") or not line.strip():
            continue
        path = line[len("+incdir+"):] if line.startswith("+incdir+") else line
        assert (ifl.REPO / path).exists(), f"không có {path}"
    assert any(l.endswith("hw/vendor/ibex/rtl/ibex_top.sv") for l in lines)
