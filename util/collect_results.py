#!/usr/bin/env python3
"""collect_results — gom kết quả trong results/ thành bảng Markdown cho báo cáo (P0.8).

  collect_results.py [--all]

Mặc định chỉ lấy lần chạy MỚI NHẤT của mỗi khóa:
  results/sim/<ip>/summary.csv      khóa = (ip, suite, sim, config)
  results/syn_fpga/summary.csv      khóa = (design)
Mỗi dòng giữ commit và phiên bản tool để truy được nguồn gốc (CLAUDE.md, quy tắc hạ tầng 7).
"""
import argparse
import csv
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def latest(rows, key):
    out = {}
    for r in rows:                      # file ghi theo thời gian → dòng sau đè dòng trước
        out[key(r)] = r
    return list(out.values())


def table(rows, cols):
    lines = ["| " + " | ".join(h for h, _ in cols) + " |", "|" + "---|" * len(cols)]
    lines += ["| " + " | ".join(str(r.get(k, "")) for _, k in cols) + " |" for r in rows]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--all", action="store_true", help="in mọi lần chạy, không chỉ lần mới nhất")
    a = ap.parse_args()
    sim = []
    for f in sorted((REPO / "results" / "sim").glob("*/summary.csv")):
        sim += list(csv.DictReader(f.open(encoding="utf-8")))
    if not a.all:
        sim = latest(sim, lambda r: (r["ip"], r["suite"], r["sim"], r["config"]))
    print("## Mô phỏng\n")
    print(table(sim, [("IP", "ip"), ("Suite", "suite"), ("Simulator", "sim_version"), ("Cấu hình", "params"),
                      ("PASS", "pass"), ("FAIL", "fail"), ("Kết quả", "status"), ("Commit", "commit"),
                      ("Thời điểm", "time")]))
    syn_f = REPO / "results" / "syn_fpga" / "summary.csv"
    if syn_f.is_file():
        syn = list(csv.DictReader(syn_f.open(encoding="utf-8")))
        if not a.all:
            syn = latest(syn, lambda r: r["design"])
        print("\n## Tổng hợp FPGA (Quartus, ràng buộc 100 MHz, Fmax ở Slow 1200mV 85C)\n")
        print(table(syn, [("Thiết kế", "design"), ("Top", "top"), ("Chip", "device"), ("Quartus", "quartus"),
                          ("LE", "le"), ("Thanh ghi", "registers"), ("Fmax (MHz)", "fmax_slow85c_mhz"),
                          ("Commit", "commit")]))


if __name__ == "__main__":
    main()
