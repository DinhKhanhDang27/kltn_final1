#!/usr/bin/env python3
"""Đo băm trên board DE0-Nano cho báo cáo: bốn đường (C, assembly, CPU nạp, DMA) trên text, ảnh và các cỡ quét.

Tác giả: Phạm Chí Đạt, Đinh Khánh Đăng.
Chạy từ gốc repo (đã nạp soc_40_dev, đã dựng build/fw_40000000hz/hash.elf):  python3 docs/report_pdf/kltn_src/do_hash.py
Ghi results/board/hash_4duong.csv.
"""
import csv
import datetime
import hashlib
import random
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "sw" / "pc_app"), str(ROOT / "util")]
import jtag_tool as jt  # noqa: E402
from boot_tool import read_image  # noqa: E402
from elfimage import symbol_address  # noqa: E402

DATA = Path(__file__).resolve().parent / "data"
ELF = ROOT / "build" / "fw_40000000hz" / "hash.elf"
CASES = [("text", "abc.txt", (DATA / "abc.txt").read_bytes()),
         ("text", "van_ban_mau.txt", (DATA / "van_ban_mau.txt").read_bytes()),
         ("text", "README.md", (ROOT / "README.md").read_bytes()),
         ("text", "naming_and_coding.md", (ROOT / "docs/guidelines/naming_and_coding.md").read_bytes()),
         ("anh", "anh_mau.png", (DATA / "anh_mau.png").read_bytes())]
CASES += [("quet", f"ngau_nhien_{n}", random.Random(1).randbytes(n)) for n in (64, 256, 1024, 2048, 4096, 8192, 10240)]


def main():
    commit = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], capture_output=True,
                            text=True).stdout.strip() + "-dirty"
    t = jt.StpTransport(0)
    try:
        d = jt.Dbg(t)
        d.activate()
        box = symbol_address(ELF, "hashbox")
        blob, addr, entry = read_image(ELF, None, None)
        d.load(blob, addr, entry, log=lambda *_: None, zero=(box,))
        rows = []
        for kind, name, data in CASES:
            r = jt.hash_data(d, box, data)
            pc = hashlib.sha256(data).hexdigest()
            row = {"time": datetime.datetime.now().astimezone().isoformat(timespec="seconds"), "commit": commit,
                   "board": "DE0-Nano", "bitstream": "soc_40_dev", "clk_hz": 40000000, "loai": kind, "ten": name,
                   "byte": len(data), "sha256": pc}
            for key in ("c", "asm", "cpu", "dma"):
                dg, cyc = r.get(key, (None, None))
                row[f"cyc_{key}"] = "" if cyc is None else cyc
                row[f"khop_{key}"] = "" if dg is None else int(dg == pc)
            rows.append(row)
            print(name, len(data), {k: (v[1], v[0] == pc) for k, v in r.items()})
    finally:
        t.close()
    out = ROOT / "results" / "board" / "hash_4duong.csv"
    with out.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    print("ghi", out.relative_to(ROOT))


if __name__ == "__main__":
    main()
