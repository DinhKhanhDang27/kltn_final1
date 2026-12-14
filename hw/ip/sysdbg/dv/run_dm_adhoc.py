#!/usr/bin/env python3
"""Chạy bench `dm` (test_sysdbg.py: DM thật + hart giả + SBA) ngoài flow chuẩn — TẠM THỜI (SPEC TBD-001).

Lý do: manifest sysdbg.yml chỉ chứa sysdbg_dtm vì util/ipgen chưa cho khai báo file vendor (đường dẫn rtl bắt buộc
nằm trong rtl/ của IP) và util/flow/lint.py chạy Verible/Icarus trên mọi file của manifest (mã vendor SV của
upstream không qua Icarus). Script này ghép: sysdbg.f (sinh từ manifest) + dv/dm_adhoc.f (file vendor + top sysdbg).

  run_dm_adhoc.py [--bench dm|vjtag] [--test T ...] [--seed N]
    dm    : test_sysdbg.py, top sysdbg (DM thật + hart giả + SBA)
    vjtag : test_vjtag.py, top tb_sysdbg_vjtag (bộ bọc sld_virtual_jtag dùng mô hình mô phỏng + DTM)

Chỉ Verilator (Icarus không biên dịch được dm_csrs.sv). Kết quả: build/sim/sysdbg_<bench>/ và một dòng trong
results/sim/sysdbg/summary.csv. Exit 1 nếu có test FAIL.
"""
from __future__ import annotations

import argparse
import datetime as dt
import os
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[4]
IP = REPO / "hw" / "ip" / "sysdbg"
sys.path.insert(0, str(REPO / "util" / "flow"))
import simflow  # noqa: E402  (dùng lại parse_results, append_summary, git_rev, tool_version)


def read_f(path: Path) -> tuple[list[Path], list[Path]]:
    files, incs = [], []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.split("//")[0].strip()
        if not line:
            continue
        if line.startswith("+incdir+"):
            incs.append(REPO / line[len("+incdir+"):])
        else:
            files.append(REPO / line)
    return files, incs


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--sim", default="verilator", choices=["verilator"])
    ap.add_argument("--bench", default="dm", choices=["dm", "vjtag"])
    ap.add_argument("--test", action="append")
    ap.add_argument("--seed", type=int)
    a = ap.parse_args()
    from cocotb_tools.runner import get_runner

    f1, i1 = read_f(IP / "sysdbg.f")
    top, module, flist = {"dm": ("sysdbg", "test_sysdbg", "dm_adhoc.f"),
                          "vjtag": ("tb_sysdbg_vjtag", "test_vjtag", "vjtag_adhoc.f")}[a.bench]
    f2, i2 = read_f(IP / "dv" / flist)
    files, incs = f1 + f2, i1 + i2
    bdir = REPO / "build" / "sim" / f"sysdbg_{a.bench}" / a.sim
    os.environ["PYTHONPATH"] = os.pathsep.join([str(IP / "dv"), os.environ.get("PYTHONPATH", "")])
    sys.path[:0] = [str(IP / "dv")]
    runner = get_runner(a.sim)
    t0 = dt.datetime.now()
    # Mã vendor không sạch với -Wall của Verilator: chỉ biên dịch, không lint (lint của vendor ngoài phạm vi)
    runner.build(sources=files, includes=incs, hdl_toplevel=top, build_dir=bdir,
                 build_args=["-Wno-fatal", "-Wno-lint", "-Wno-style", "-Wno-WIDTH", "-Wno-UNOPTFLAT"],
                 timescale=("1ns", "1ps"), always=True, log_file=bdir / "build.log")
    xml = bdir / "results.xml"
    xml.unlink(missing_ok=True)
    filt = None if not a.test else r"(^|\.)(" + "|".join(re.escape(t) for t in a.test) + ")$"
    try:
        runner.test(test_module=module, hdl_toplevel=top, build_dir=bdir, test_dir=bdir,
                    results_xml=xml, seed=a.seed, test_filter=filt)
    except Exception as e:  # runner ném lỗi khi có test FAIL; kết quả lấy từ xml
        if not xml.is_file():
            print(f"lỗi mô phỏng: {e}")
    ok, bad, failed = simflow.parse_results(xml)
    status = "PASS" if bad == 0 and ok > 0 else "FAIL"
    print(f"[{status}] sysdbg/{a.bench} (ngoài flow) sim={a.sim}: {ok} PASS, {bad} FAIL" + (f" ({', '.join(failed)})" if failed else ""))
    simflow.append_summary("sysdbg", {
        "time": t0.isoformat(timespec="seconds"), "commit": simflow.git_rev(), "ip": "sysdbg", "bench": a.bench,
        "suite": "adhoc", "sim": a.sim, "sim_version": simflow.tool_version(a.sim), "config": "-", "params": "-",
        "pass": ok, "fail": bad, "status": status,
        "seconds": round((dt.datetime.now() - t0).total_seconds(), 1),
        "cmd": "hw/ip/sysdbg/dv/run_dm_adhoc.py " + " ".join(sys.argv[1:])})
    return 1 if status == "FAIL" else 0


if __name__ == "__main__":
    sys.exit(main())
