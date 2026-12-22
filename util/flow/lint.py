#!/usr/bin/env python3
"""lint — kiểm tra RTL của IP (CLAUDE.md, quy tắc hạ tầng 5).

  lint.py [ip ...] [--fix-format]

Với mỗi IP (mặc định: mọi IP có manifest):
  1. Verilator --lint-only -Wall trên danh sách file đã resolve (ipgen), top = module top trong manifest.
     Waiver: lint/<ip>.vlt (file cấu hình Verilator, mỗi dòng waiver phải có comment lý do).
     1b. iverilog -g2012 elaborate (bắt lỗi Verilator bỏ qua, vd. dùng tín hiệu trước khi khai báo).
  2. Verible lint (luật lowRISC: vendor/ibex/vendor/lowrisc_ip/lint/tools/veriblelint/
     lowrisc-styleguide.rules.verible_lint) trên file RTL của chính IP. Waiver: lint/<ip>.vbw.
  3. Định dạng: verible-verilog-format --verify (mặc định, giống lowRISC). --fix-format để sửa tại chỗ.
Exit 1 nếu có cảnh báo/lỗi chưa được waive.
"""
from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "util" / "ipgen"))
import ipgen  # noqa: E402

RULES = REPO / "vendor/ibex/vendor/lowrisc_ip/lint/tools/veriblelint/lowrisc-styleguide.rules.verible_lint"


LINT_DIR = REPO / "lint"
VENDOR = REPO / "vendor"


def verible(tool: str) -> str:
    p = shutil.which(tool) or next(iter(sorted(Path.home().glob(f"tools/verible*/bin/{tool}"))), None)
    if not p:
        raise SystemExit(f"lint: không tìm thấy {tool}")
    return str(p)


def run(cmd: list[str]) -> tuple[int, str]:
    r = subprocess.run(cmd, capture_output=True, text=True, cwd=REPO)
    return r.returncode, (r.stdout + r.stderr).strip()


def lint_ip(ip: ipgen.Ip, ips: dict, fix: bool) -> bool:
    # fpga_sim = True: lint cả file chỉ-FPGA (fpga_rtl) cùng mô hình primitive Quartus của chúng (D110)
    files, incs = ipgen.sources(ip.name, ips, fpga_sim=True)
    own = [ip.dir / f for f in ip.data["rtl"]]
    ok = True
    # 1. Verilator
    vlt = sorted(LINT_DIR.glob(f"{ip.name}.vlt"))
    cmd = ["verilator", "--lint-only", "-Wall", "--top-module", ip.data["top"]]
    cmd += [f"-I{p}" for p in incs] + [str(p) for p in vlt] + [str(p) for p in files]
    rc, out = run(cmd)
    print(f"  [{'OK' if rc == 0 else 'FAIL'}] verilator -Wall" + (f" (waiver: {', '.join(p.name for p in vlt)})" if vlt else ""))
    if rc:
        ok = False; print("    " + out.replace("\n", "\n    "))
    # 1b. Icarus elaborate: nghiêm hơn Verilator ở vài điểm (vd. dùng tín hiệu trước khi khai báo)
    is_pkg = any(re.search(rf"^\s*package\s+{re.escape(ip.data['top'])}\b", (ip.dir / f).read_text(), re.M)
                 for f in ip.data["rtl"])
    if is_pkg:
        # Icarus cần ít nhất một module; package được kiểm khi IP dùng nó elaborate
        print("  [SKIP] iverilog elaborate (IP chỉ gồm package)")
    elif ip.data.get("vendor_f") or any(VENDOR in p.parents for p in files):
        # Mã vendor (Ibex) dùng cú pháp SystemVerilog mà Icarus không hỗ trợ (D84); Verilator đã elaborate đủ
        print("  [SKIP] iverilog elaborate (IP có mã vendor dùng SystemVerilog Icarus không hỗ trợ)")
    else:
        cmd = ["iverilog", "-g2012", "-o", "/dev/null", "-s", ip.data["top"]] + [f"-I{p}" for p in incs]
        rc, out = run(cmd + [str(p) for p in files])
        errs = [l for l in out.splitlines() if "error" in l.lower()]
        print(f"  [{'OK' if rc == 0 else 'FAIL'}] iverilog elaborate")
        if rc:
            ok = False; print("    " + "\n    ".join(errs or out.splitlines()[-5:]))
    # 2. Verible lint
    vbw = sorted(LINT_DIR.glob(f"{ip.name}.vbw"))
    cmd = [verible("verible-verilog-lint"), f"--rules_config={RULES}"]
    if vbw:
        cmd.append("--waiver_files=" + ",".join(str(p) for p in vbw))
    rc, out = run(cmd + [str(p) for p in own])
    print(f"  [{'OK' if rc == 0 else 'FAIL'}] verible-lint (luật lowRISC)")
    if rc:
        ok = False; print("    " + out.replace(str(REPO) + "/", "").replace("\n", "\n    "))
    # 3. Định dạng
    vf = verible("verible-verilog-format")
    if fix:
        run([vf, "--inplace"] + [str(p) for p in own])
    bad = [p for p in own if run([vf, "--verify", str(p)])[0] != 0]
    print(f"  [{'OK' if not bad else 'FAIL'}] verible-format" +
          (f": chưa định dạng {', '.join(p.name for p in bad)} (chạy: make lint FIX=1)" if bad else ""))
    return ok and not bad


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ips", nargs="*")
    ap.add_argument("--fix-format", action="store_true")
    a = ap.parse_args()
    ips = ipgen.discover()
    names = a.ips or sorted(ips)
    bad = []
    for n in names:
        if n not in ips:
            print(f"[FAIL] {n}: không có manifest"); bad.append(n); continue
        print(f"== {n}")
        if not lint_ip(ips[n], ips, a.fix_format):
            bad.append(n)
    print(f"Lint: {len(names) - len(bad)}/{len(names)} IP sạch" + (f"; lỗi: {', '.join(bad)}" if bad else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
