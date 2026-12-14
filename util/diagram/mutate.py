#!/usr/bin/env python3
"""Mutation test cho bộ vẽ sơ đồ (CLAUDE.md quy tắc 11). Mỗi mutant trong mutants.yml được áp vào BẢN SAO của
util/diagram rồi chạy lại bộ test; mutant "bị bắt" khi pytest báo FAIL. Không đụng vào repo thật.

Dùng: python util/diagram/mutate.py [--id D1 ...]     (exit 0 khi mọi mutant bị bắt)
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--id", action="append")
    a = ap.parse_args()
    spec = yaml.safe_load((HERE / "mutants.yml").read_text(encoding="utf-8"))
    mutants = [m for m in spec["mutants"] if not a.id or m["id"] in a.id]
    caught = 0
    for m in mutants:
        with tempfile.TemporaryDirectory(prefix=f"mut_dgm_{m['id']}_") as td:
            t = Path(td)
            dst = t / "util" / "diagram"
            shutil.copytree(HERE, dst, ignore=shutil.ignore_patterns("__pycache__", ".pytest_cache", "node_modules", "*.png"))
            (dst / "node" / "node_modules").symlink_to(HERE / "node" / "node_modules")
            tgt = dst / m["file"]
            src = tgt.read_text(encoding="utf-8")
            if src.count(m["from"]) != 1:
                print(f"[ERR     ] {m['id']}: chuỗi 'from' xuất hiện {src.count(m['from'])} lần trong {m['file']}")
                continue
            tgt.write_text(src.replace(m["from"], m["to"]), encoding="utf-8")
            # repo giả: test_repo_diagrams_are_up_to_date cần REPO của bản sao; bỏ qua test đó (kiểm hình thật nằm ở make check)
            r = subprocess.run([sys.executable, "-m", "pytest", "-q", "-x", "-p", "no:cacheprovider",
                                "--deselect", "test_diagram.py::test_repo_diagrams_are_up_to_date", str(dst)],
                               capture_output=True, text=True, cwd=t)
            hit = r.returncode != 0
            caught += hit
            print(f"[{'BẮT ĐƯỢC' if hit else 'LỌT':8s}] {m['id']} {m.get('note', '')}")
    n = len(mutants)
    print(f"Tổng: {caught}/{n} mutant bị bắt")
    return 0 if caught == n else 1


if __name__ == "__main__":
    sys.exit(main())
