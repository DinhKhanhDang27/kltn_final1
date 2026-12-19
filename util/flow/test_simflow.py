"""Test của util/flow/simflow.py (CLAUDE.md quy tắc 11): chế độ fail-fast của mutation test."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import simflow  # noqa: E402


def test_mutation_stops_at_first_failure_by_default():
    assert simflow.mutation_extra_env(False) == {"COCOTB_MAX_FAILURES": "1"}


def test_no_fail_fast_runs_every_test():
    assert simflow.mutation_extra_env(True) == {}


def test_cli_flag_and_make_variables(tmp_path):
    import subprocess
    root = Path(__file__).resolve().parents[2]
    out = subprocess.run(["make", "-n", "mutate", "IP=x", "ID=M1 M2", "NOFF=1"], cwd=root,
                         capture_output=True, text=True).stdout
    assert "--id M1 --id M2" in out and "--no-fail-fast" in out
    out = subprocess.run(["make", "-n", "mutate", "IP=x"], cwd=root, capture_output=True, text=True).stdout
    assert "--no-fail-fast" not in out


# ---- config phải bị từ chối lúc elaborate (_expect: elab_fail)
import pytest  # noqa: E402


def test_split_config_separates_control_keys():
    params, ctrl = simflow.split_config({"Depth": 3, "_expect": "elab_fail", "_expect_msg": "power of 2"})
    assert params == {"Depth": 3}
    assert ctrl == {"_expect": "elab_fail", "_expect_msg": "power of 2"}
    assert simflow.split_config(None) == ({}, {})


def test_elab_fail_requires_message():
    with pytest.raises(SystemExit):
        simflow.split_config({"Depth": 3, "_expect": "elab_fail"})
    with pytest.raises(SystemExit):
        simflow.split_config({"_expect": "maybe"})


def test_judge_elab_fail():
    assert simflow.judge_elab_fail(False, "ERROR: Depth must be a power of 2", "power of 2") == (1, 0, [])
    assert simflow.judge_elab_fail(True, "", "power of 2")[1] == 1           # build được = FAIL
    assert simflow.judge_elab_fail(False, "syntax error", "power of 2")[1] == 1   # lỗi khác = FAIL


@pytest.mark.parametrize("sim", ["icarus", "verilator"])
def test_elab_fail_end_to_end(tmp_path, sim):
    """prim_fifo_sync với Depth = 3 phải bị từ chối ở cả hai simulator; Depth = 4 thì không."""
    import shutil
    root = Path(__file__).resolve().parents[2]
    for d in ("rtl", "dv"):
        shutil.copytree(root / d / "prim_fifo_sync", tmp_path / d / "prim_fifo_sync",
                        ignore=shutil.ignore_patterns("__pycache__"))
    (tmp_path / "dv" / "prim_fifo_sync" / "prim_fifo_sync_tests.yml").write_text(
        "benches:\n  fifo:\n    toplevel: prim_fifo_sync\n    module: test_prim_fifo_sync\n    configs:\n"
        "      bad: {Depth: 3, _expect: elab_fail, _expect_msg: 'power of 2'}\n"
        "      good_but_expected_bad: {Depth: 4, _expect: elab_fail, _expect_msg: 'power of 2'}\n"
        "suites:\n  regress:\n    - {bench: fifo, sims: [icarus], configs: all, tests: all}\n", encoding="utf-8")
    assert simflow.run_one("prim_fifo_sync", "fifo", sim, "bad", None, root=tmp_path,
                           build_root=tmp_path / "build", quiet=True) == (1, 0, [])
    ok, bad, _ = simflow.run_one("prim_fifo_sync", "fifo", sim, "good_but_expected_bad", None, root=tmp_path,
                                 build_root=tmp_path / "build", quiet=True)
    assert (ok, bad) == (0, 1)


def test_bench_sources_appends_extra_rtl(tmp_path):
    (tmp_path / "dv").mkdir()
    (tmp_path / "dv" / "tb.sv").write_text("module tb; endmodule\n")
    base = [tmp_path / "rtl" / "a.sv"]
    assert simflow.bench_sources(tmp_path, base, {}) == base
    assert simflow.bench_sources(tmp_path, base, {"extra_rtl": ["dv/tb.sv"]}) == base + [tmp_path / "dv" / "tb.sv"]
    with pytest.raises(SystemExit):
        simflow.bench_sources(tmp_path, base, {"extra_rtl": ["dv/missing.sv"]})


def test_merge_ip_sources_dedupes_and_puts_other_ips_first():
    a, b, c = Path("a.sv"), Path("b.sv"), Path("c.sv")
    files, incs = simflow.merge_ip_sources([b, c], [Path("i1")], [a, b], [Path("i1"), Path("i2")])
    assert files == [a, b, c]
    assert incs == [Path("i1"), Path("i2")]
