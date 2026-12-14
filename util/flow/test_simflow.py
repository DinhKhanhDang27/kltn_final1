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
