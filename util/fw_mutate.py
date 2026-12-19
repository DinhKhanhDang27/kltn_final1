#!/usr/bin/env python3
"""fw_mutate — mutation test cho bootloader (TBD-BOOT-010): cài lỗi vào bản sao của fw/boot/bootloader.c theo
fw/boot/test/mutants.yml, dựng harness máy chủ từ bản sao, chạy lại bộ test sw/pc_app, báo mutant nào bị bắt.

  fw_mutate.py [--id M1 --id M2 ...]     chỉ chạy các mutant được chọn (mặc định: tất cả)

Không sửa file nguồn: bản mutant nằm trong thư mục tạm. Kết quả ghi thêm vào results/fw/mutation.csv.
Thoát mã 1 nếu có mutant (không tương đương) còn sống hoặc lỗi dựng.
Tác giả: Phạm Chí Đạt.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "sw" / "pc_app"))
from host_board import build_harness  # noqa: E402

MUTANTS = ROOT / "fw/boot/test/mutants.yml"
RESULTS = ROOT / "results/fw/mutation.csv"


def apply(source: str, old: str, new: str) -> str:
    if source.count(old) != 1:
        raise ValueError(f"`old` phải xuất hiện đúng một lần, thực tế {source.count(old)}")
    return source.replace(old, new)


def run_mutant(m: dict, tmp: Path) -> tuple[str, str]:
    """Trả (trạng thái, ghi chú): BỊ BẮT | SỐNG | LỖI DỰNG."""
    src = (ROOT / "fw/boot/bootloader.c").read_text(encoding="utf-8")
    mut = tmp / "bootloader.c"
    mut.write_text(apply(src, m["old"], m["new"]), encoding="utf-8")
    try:
        exe = build_harness(tmp / "out", boot_src=mut)
    except subprocess.CalledProcessError:
        return "LỖI DỰNG", "mutant không biên dịch được"
    env = {**os.environ, "BOOT_HARNESS_EXE": str(exe)}
    r = subprocess.run(
        [sys.executable, "-m", "pytest", "-q", "-x", "-p", "no:cacheprovider", str(ROOT / "sw/pc_app")],
        capture_output=True, text=True, env=env, cwd=ROOT, timeout=900,
    )
    if r.returncode == 0:
        return "SỐNG", ""
    fails = [ln for ln in r.stdout.splitlines() if ln.startswith("FAILED")]
    return "BỊ BẮT", (fails[0].split(" - ")[0].replace("FAILED ", "") if fails else "")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--id", action="append", default=[])
    ap.add_argument("--no-record", action="store_true", help="không ghi results/fw/mutation.csv")
    args = ap.parse_args(argv)
    mutants = yaml.safe_load(MUTANTS.read_text(encoding="utf-8"))["mutants"]
    if args.id:
        mutants = [m for m in mutants if m["id"] in args.id]
    commit = subprocess.run(["git", "describe", "--always", "--dirty"], capture_output=True, text=True, cwd=ROOT).stdout.strip()
    rows, bad = [], 0
    for m in mutants:
        with tempfile.TemporaryDirectory() as td:
            status, note = run_mutant(m, Path(td))
        equiv = bool(m.get("equivalent"))
        if equiv and status == "SỐNG":
            status = "SỐNG (tương đương)"
        elif status != "BỊ BẮT":
            bad += 1
        print(f"{m['id']:4} {status:20} {m['desc']}  {note}")
        rows.append([dt.datetime.now().isoformat(timespec="seconds"), commit, m["id"], status, note, "util/fw_mutate.py"])
    killed = sum(r[3] == "BỊ BẮT" for r in rows)
    print(f"bị bắt {killed}/{len(rows)}; không tương đương còn sống hoặc lỗi dựng: {bad}")
    if rows and not args.no_record:
        RESULTS.parent.mkdir(parents=True, exist_ok=True)
        new = not RESULTS.exists()
        with RESULTS.open("a", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            if new:
                w.writerow(["time", "commit", "mutant", "status", "first_failing_test", "cmd"])
            w.writerows(rows)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
