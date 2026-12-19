#!/usr/bin/env python3
"""Mutation test cho generator reggen. Mỗi mutant trong mutants.yml được áp vào BẢN SAO của util/reggen
và rtl/apb_pkg, rồi chạy lại bộ test; mutant "bị bắt" khi pytest báo FAIL. Không đụng vào repo thật.

Dùng: python util/reggen/mutate.py [--id R1 ...]     (exit 0 khi mọi mutant bị bắt)
"""
from __future__ import annotations

import argparse
import datetime as dt
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(REPO / "util" / "flow"))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--id", action="append")
    a = ap.parse_args()
    spec = yaml.safe_load((HERE / "mutants.yml").read_text(encoding="utf-8"))
    mutants = [m for m in spec["mutants"] if not a.id or m["id"] in a.id]
    caught = 0
    for m in mutants:
        with tempfile.TemporaryDirectory(prefix=f"mut_reggen_{m['id']}_") as td:
            t = Path(td)
            shutil.copytree(HERE, t / "util" / "reggen", ignore=shutil.ignore_patterns("__pycache__", ".pytest_cache"))
            shutil.copytree(REPO / "rtl" / "apb_pkg", t / "rtl" / "apb_pkg")
            tgt = t / spec["file"]
            src = tgt.read_text(encoding="utf-8")
            if src.count(m["from"]) != 1:
                print(f"[ERR     ] {m['id']}: chuỗi 'from' xuất hiện {src.count(m['from'])} lần trong {spec['file']}")
                continue
            tgt.write_text(src.replace(m["from"], m["to"]), encoding="utf-8")
            r = subprocess.run([sys.executable, "-m", "pytest", "-q", "-x", "-p", "no:cacheprovider",
                                str(t / "util" / "reggen")], capture_output=True, text=True, cwd=t)
            hit = r.returncode != 0
            caught += hit
            print(f"[{'BẮT ĐƯỢC' if hit else 'LỌT':8s}] {m['id']} {m.get('note', '')}")
    n = len(mutants)
    print(f"Tổng: {caught}/{n} mutant bị bắt")
    return 0 if caught == n else 1


if __name__ == "__main__":
    sys.exit(main())
