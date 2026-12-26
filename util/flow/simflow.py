#!/usr/bin/env python3
"""simflow — chạy mô phỏng và mutation test cho IP, đọc cấu hình từ dv/<ip>/<ip>_tests.yml, dv/<ip>/<ip>_mutants.yml (D105).

IP có `flow: uvm` trong <ip>_tests.yml chạy bằng UVM trên Vivado xsim (uvmflow.py, D115); còn lại chạy cocotb.

Danh sách file nguồn luôn lấy từ manifest qua ipgen (D24), không liệt kê lại ở đây.
Một IP có thể có nhiều bench (testbench cho từng khối con và cho top), ví dụ sha256: core, engine (D30).

  simflow.py sim <ip> [--suite S] [--bench B] [--sim icarus|verilator] [--config C] [--test T ...] [--seed N]
  simflow.py regress [--suite S]           chạy suite S cho mọi IP có dv/<ip>/<ip>_tests.yml
  simflow.py mutate <ip> [--id M ...] [--no-fail-fast]
                                           chạy mutation test; exit 1 nếu có mutant lọt. Mặc định dừng ở test FAIL
                                           đầu tiên của mỗi mutant (COCOTB_MAX_FAILURES = 1)

dv/<ip>/<ip>_tests.yml:
  benches:
    <bench>: {toplevel: <module>, module: <python test module>,
              verilator_args: [<cờ>],                            # (tùy chọn) thay cho mặc định ['-Wall'] khi build Verilator (mã vendor)
              extra_ips: [<ip>],                                 # (tùy chọn) IP khác cùng biên dịch (test tích hợp); file lấy từ manifest của chúng
              extra_rtl: [<file>],                               # (tùy chọn) file chỉ dùng cho test, tính từ thư mục dv/<ip>/,
                                                                 # biên dịch sau file của manifest (ví dụ wrapper cổng rời)
              configs: {<cfg>: {<Tham số HDL>: <giá trị>}}}      # tham số cũng xuất ra env PARAM_<tên>
    Khóa bắt đầu bằng '_' trong một config không phải tham số HDL:
      _expect: elab_fail      config này PHẢI bị từ chối lúc elaborate (kiểm tham số sai, REQ-CFG-*):
                              build lỗi và log build khớp _expect_msg → PASS; build thành công → FAIL
      _expect_msg: <regex>    bắt buộc khi _expect = elab_fail; tìm trong build.log (tránh tính nhầm lỗi khác)
  suites:
    <suite>: [ {bench: <bench>, sims: [...], configs: [...] | all, tests: [...] | all, env: {...}}, ... ]
dv/<ip>/<ip>_mutants.yml:
  sim: icarus
  copy: [<thư mục>]                                    # (tùy chọn) thư mục từ gốc repo chép thêm vào bản sao tạm của mỗi mutant
  benches: {<bench>: {tests: [...], configs: [...]}}   # test + cấu hình dùng để bắt mutant của bench
  mutants: [{id, bench, file, from, to, configs?, note?}]   # file tính từ gốc repo, 'from' khớp đúng 1 lần

Layout (D105): RTL ở rtl/<ip>/, test ở dv/<ip>/, waiver ở lint/. Mutation chép rtl/, dv/, lint/ và symlink vendor/.

Kết quả: build/sim/<ip>/<bench>/... (log, results.xml) và một dòng / lần chạy trong
results/sim/<ip>/summary.csv (commit, phiên bản simulator, lệnh).
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "util" / "ipgen"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import ipgen  # noqa: E402
import uvmflow  # noqa: E402

DV_COMMON = REPO / "dv" / "common"


# ----------------------------------------------------------------------------- tiện ích
def git_rev() -> str:
    try:
        rev = subprocess.run(["git", "-C", str(REPO), "rev-parse", "--short", "HEAD"],
                             capture_output=True, text=True, check=True).stdout.strip()
        # chỉ tính file ảnh hưởng tới kết quả: bỏ qua tài liệu (doc/) và git hook
        dirty = subprocess.run(["git", "-C", str(REPO), "status", "--porcelain", "--", "rtl", "dv", "lint", "vendor",
                                "util", ":(exclude)util/hooks"],
                               capture_output=True, text=True).stdout.strip()
        return rev + ("-dirty" if dirty else "")
    except Exception:
        return "unknown"


def tool_version(sim: str) -> str:
    cmd = {"icarus": ["iverilog", "-V"], "verilator": ["verilator", "--version"], "xsim": ["xsim", "--version"]}[sim]
    try:
        return subprocess.run(cmd, capture_output=True, text=True).stdout.splitlines()[0].strip()[:60]
    except Exception:
        return "unknown"


def dv_dir(ip: ipgen.Ip) -> Path:
    """Thư mục test của IP: dv/<ip>/ (cùng gốc với rtl/<ip>/, dù gốc là repo thật hay bản sao mutation)."""
    return ip.dir.parents[1] / "dv" / ip.name


def load_tests_yml(ip: ipgen.Ip) -> dict:
    p = dv_dir(ip) / f"{ip.name}_tests.yml"
    if not p.is_file():
        raise SystemExit(f"{ip.name}: thiếu {p.relative_to(REPO)}")
    cfg = yaml.safe_load(p.read_text(encoding="utf-8"))
    for k in ("benches", "suites"):
        if k not in cfg:
            raise SystemExit(f"{p.relative_to(REPO)}: thiếu khóa '{k}'")
    for b, bc in cfg["benches"].items():
        for k in ("toplevel", "module", "configs"):
            if k not in bc:
                raise SystemExit(f"{p.relative_to(REPO)}: bench '{b}' thiếu khóa '{k}'")
    for s, runs in cfg["suites"].items():
        for r in runs:
            if r.get("bench") not in cfg["benches"]:
                raise SystemExit(f"{p.relative_to(REPO)}: suite '{s}' tham chiếu bench lạ '{r.get('bench')}'")
    return cfg


def split_config(raw: dict | None) -> tuple[dict, dict]:
    """Tách config thành (tham số HDL, khóa điều khiển bắt đầu bằng '_')."""
    raw = dict(raw or {})
    ctrl = {k: v for k, v in raw.items() if str(k).startswith("_")}
    params = {k: v for k, v in raw.items() if not str(k).startswith("_")}
    exp = ctrl.get("_expect")
    if exp not in (None, "elab_fail"):
        raise SystemExit(f"_expect lạ: {exp!r} (chỉ nhận 'elab_fail')")
    if exp == "elab_fail" and not ctrl.get("_expect_msg"):
        raise SystemExit("config có _expect: elab_fail phải khai _expect_msg (regex tìm trong build.log)")
    return params, ctrl


def judge_elab_fail(built: bool, log_text: str, msg_re: str) -> tuple[int, int, list[str]]:
    """Kết quả của một config phải bị từ chối: (PASS, FAIL, lý do)."""
    if built:
        return 0, 1, ["(build thành công nhưng config phải bị từ chối lúc elaborate)"]
    if not re.search(msg_re, log_text):
        return 0, 1, [f"(build lỗi nhưng log không khớp _expect_msg {msg_re!r})"]
    return 1, 0, []


def merge_ip_sources(files: list[Path], incs: list[Path], more_files: list[Path],
                     more_incs: list[Path]) -> tuple[list[Path], list[Path]]:
    """Gộp nguồn của IP khác vào trước (để package của chúng được biên dịch trước), bỏ trùng, giữ thứ tự."""
    out_f = list(dict.fromkeys([*more_files, *files]))
    out_i = list(dict.fromkeys([*incs, *more_incs]))
    return out_f, out_i


def bench_sources(dv_path: Path, files: list[Path], bc: dict) -> list[Path]:
    """Danh sách file biên dịch của một bench: file manifest + extra_rtl (file chỉ dùng cho test)."""
    extra = [dv_path / f for f in bc.get("extra_rtl", [])]
    for f in extra:
        if not f.is_file():
            raise SystemExit(f"extra_rtl: không có file {f}")
    return list(files) + extra


def parse_results(xml: Path) -> tuple[int, int, list[str]]:
    """(số PASS, số FAIL, danh sách test FAIL) từ results.xml của cocotb."""
    if not xml.is_file():
        return 0, 1, ["(không có results.xml — mô phỏng lỗi trước khi chạy test)"]
    ok, bad, failed = 0, 0, []
    for tc in ET.parse(xml).getroot().iter("testcase"):
        if tc.find("skipped") is not None:
            continue
        if tc.find("failure") is not None or tc.find("error") is not None:
            bad += 1
            failed.append(tc.get("name"))
        else:
            ok += 1
    return ok, bad, failed


def append_summary(ip: str, row: dict) -> None:
    out = REPO / "results" / "sim" / ip / "summary.csv"
    out.parent.mkdir(parents=True, exist_ok=True)
    new = not out.is_file()
    with out.open("a", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(row), lineterminator="\n")  # LF, không CRLF
        if new:
            w.writeheader()
        w.writerow(row)


# ----------------------------------------------------------------------------- một lần mô phỏng
def run_one(ip_name: str, bench: str, sim: str, config: str, tests: list[str] | None, *,
            root: Path = REPO, build_root: Path | None = None, extra_env: dict | None = None,
            seed: int | None = None, quiet: bool = False) -> tuple[int, int, list[str]]:
    from cocotb_tools.runner import get_runner

    ips = ipgen.discover(root)
    ip = ips[ip_name]
    bc = load_tests_yml(ip)["benches"][bench]
    params, ctrl = split_config(bc["configs"][config])
    files, incs = ipgen.sources(ip_name, ips, root)
    for dep in bc.get("extra_ips", []):
        more_f, more_i = ipgen.sources(dep, ips, root)
        files, incs = merge_ip_sources(files, incs, more_f, more_i)
    files = bench_sources(dv_dir(ip), files, bc)
    bdir = (build_root or REPO / "build" / "sim" / ip_name) / bench / f"{sim}_{config}"
    env = {f"PARAM_{k}": str(v) for k, v in params.items()}
    env.update({k: str(v) for k, v in (extra_env or {}).items()})
    os.environ["PYTHONPATH"] = os.pathsep.join([str(dv_dir(ip)), str(DV_COMMON),
                                                os.environ.get("PYTHONPATH", "")])
    sys.path[:0] = [str(dv_dir(ip)), str(DV_COMMON)]
    runner = get_runner(sim)
    build_args = list(bc.get("verilator_args", ["-Wall"])) if sim == "verilator" else []
    if ctrl.get("_expect") == "elab_fail":
        built = True
        try:
            runner.build(sources=files, includes=incs, hdl_toplevel=bc["toplevel"], parameters=params,
                         build_dir=bdir, build_args=build_args, timescale=("1ns", "1ps"), always=True,
                         log_file=bdir / "build.log")
        except Exception:
            built = False
        log = bdir / "build.log"
        return judge_elab_fail(built, log.read_text(errors="replace") if log.is_file() else "",
                               ctrl["_expect_msg"])
    try:
        runner.build(sources=files, includes=incs, hdl_toplevel=bc["toplevel"], parameters=params,
                     build_dir=bdir, build_args=build_args, timescale=("1ns", "1ps"), always=True,
                     log_file=bdir / "build.log")
    except Exception:                            # build lỗi = FAIL, không được làm dừng cả regress
        print(f"  BUILD LỖI ({bench}, {sim}, {config}) — xem {bdir / 'build.log'}")
        return 0, 1, ["(build lỗi)"]
    xml = bdir / "results.xml"
    xml.unlink(missing_ok=True)
    # cocotb 2 so filter với tên đầy đủ "<module>.<test>" → khớp đúng tên test ở cuối
    filt = None if not tests else r"(^|\.)(" + "|".join(re.escape(t) for t in tests) + ")$"
    try:
        runner.test(test_module=bc["module"], hdl_toplevel=bc["toplevel"], build_dir=bdir,
                    test_dir=bdir, results_xml=xml, extra_env=env, seed=seed, test_filter=filt,
                    log_file=bdir / "test.log" if quiet else None)
    except Exception as e:                       # runner ném lỗi khi có test FAIL; kết quả lấy từ xml
        if not xml.is_file():
            print(f"  lỗi mô phỏng: {e}")
    return parse_results(xml)


# ----------------------------------------------------------------------------- lệnh
def is_uvm(ip: ipgen.Ip) -> bool:
    p = dv_dir(ip) / f"{ip.name}_tests.yml"
    return p.is_file() and yaml.safe_load(p.read_text(encoding="utf-8")).get("flow") == "uvm"


def cmd_sim_uvm(a) -> int:
    if a.sim not in (None, "xsim"):
        raise SystemExit(f"{a.ip}: testbench UVM chỉ chạy bằng xsim")
    cfg = uvmflow.load(a.ip)
    seed = a.seed or 1
    t0 = dt.datetime.now()
    res = uvmflow.run_plan(a.ip, uvmflow.plan(a.ip, cfg, a.suite, a.config, a.test), cfg, seed=seed)
    uvmflow.record(a.ip, res)
    for c in dict.fromkeys(r["config"] for r in res):
        rs = [r for r in res if r["config"] == c]
        bad = [r["seq"] or r["note"] for r in rs if r["status"] != "PASS"]
        print(f"[{'FAIL' if bad else 'PASS'}] {a.ip}/uvm suite={a.suite} sim=xsim config={c}: "
              f"{len(rs) - len(bad)} PASS, {len(bad)} FAIL" + (f" ({', '.join(bad)})" if bad else ""))
        append_summary(a.ip, {
            "time": t0.isoformat(timespec="seconds"), "commit": git_rev(), "ip": a.ip, "bench": "uvm",
            "suite": "select" if a.test else a.suite, "sim": "xsim", "sim_version": tool_version("xsim"), "config": c,
            "params": yaml.safe_dump(dict(cfg["configs"][c] or {}), default_flow_style=True, width=10**6).strip(),
            "pass": len(rs) - len(bad), "fail": len(bad), "status": "FAIL" if bad else "PASS",
            "seconds": round(sum(r["seconds"] for r in rs), 1), "cmd": "util/flow/simflow.py " + " ".join(sys.argv[1:])})
    return int(any(r["status"] != "PASS" for r in res) or not res)


def cmd_frun(a) -> int:
    ip, seq = uvmflow.parse_frun(a.args)
    return cmd_sim_uvm(argparse.Namespace(ip=ip, suite="regress", sim=None, config=None, test=[seq], seed=None))


def cmd_sim(a) -> int:
    ips = ipgen.discover()
    if a.ip not in ips:
        raise SystemExit(f"không có IP '{a.ip}'")
    if is_uvm(ips[a.ip]):
        return cmd_sim_uvm(a)
    tcfg = load_tests_yml(ips[a.ip])
    runs = tcfg["suites"].get(a.suite)
    if runs is None:
        raise SystemExit(f"{a.ip}: không có suite '{a.suite}' (có: {', '.join(tcfg['suites'])})")
    total_bad = 0
    for run in runs:
        bench = run["bench"]
        if a.bench and bench != a.bench:
            continue
        bconf = tcfg["benches"][bench]["configs"]
        cfgs = list(bconf) if run.get("configs", "all") == "all" else run["configs"]
        cfgs = [a.config] if a.config else cfgs
        tests = a.test or (None if run.get("tests", "all") == "all" else run["tests"])
        for sim in ([a.sim] if a.sim else run["sims"]):
            for c in cfgs:
                t0 = dt.datetime.now()
                ok, bad, failed = run_one(a.ip, bench, sim, c, tests, extra_env=run.get("env"), seed=a.seed)
                status = "PASS" if bad == 0 and ok > 0 else "FAIL"   # 0 test chạy cũng là FAIL
                total_bad += status == "FAIL"
                print(f"[{status}] {a.ip}/{bench} suite={a.suite} sim={sim} config={c}: {ok} PASS, {bad} FAIL"
                      + (f" ({', '.join(failed)})" if failed else ""))
                append_summary(a.ip, {
                    "time": t0.isoformat(timespec="seconds"), "commit": git_rev(), "ip": a.ip,
                    "bench": bench, "suite": a.suite, "sim": sim, "sim_version": tool_version(sim),
                    "config": c, "params": yaml.safe_dump(dict(bconf[c] or {}), default_flow_style=True, width=10**6).strip(),
                    "pass": ok, "fail": bad, "status": status,
                    "seconds": round((dt.datetime.now() - t0).total_seconds(), 1),
                    "cmd": "util/flow/simflow.py " + " ".join(sys.argv[1:])})
    return 1 if total_bad else 0


def cmd_regress(a) -> int:
    rc = 0
    for name, ip in sorted(ipgen.discover().items()):
        if not (dv_dir(ip) / f"{name}_tests.yml").is_file():
            print(f"[SKIP] {name}: chưa có dv/{name}/{name}_tests.yml")
            continue
        if not is_uvm(ip) and a.suite not in load_tests_yml(ip)["suites"]:
            print(f"[SKIP] {name}: không có suite '{a.suite}'")
            continue
        rc |= cmd_sim(argparse.Namespace(ip=name, suite=a.suite, bench=None, sim=None, config=None,
                                         test=None, seed=a.seed))
    return rc


def mutation_extra_env(no_fail_fast: bool) -> dict:
    """Mutation chỉ cần MỘT test FAIL để coi mutant bị bắt: dừng regress ở lần FAIL đầu (COCOTB_MAX_FAILURES = 1).
    --no-fail-fast chạy hết bench (để xem mutant bị bắt bởi những test nào). Khi dừng sớm, cocotb tính các test
    chưa chạy là FAIL nên số "F" trong dòng kết quả gồm cả chúng (ví dụ 9P/11F)."""
    return {} if no_fail_fast else {"COCOTB_MAX_FAILURES": "1"}


def is_control(m: dict) -> bool:
    """Mutant đối chứng: không đổi gì, phải LỌT (CLAUDE.md 7.3); bị bắt nghĩa là bench tự FAIL."""
    return m["from"] == m["to"]


def cmd_mutate(a) -> int:
    ips = ipgen.discover()
    ip = ips[a.ip]
    spec = yaml.safe_load((dv_dir(ip) / f"{ip.name}_mutants.yml").read_text(encoding="utf-8"))
    mutants = [m for m in spec["mutants"] if not a.id or m["id"] in a.id]
    uvm = is_uvm(ip)
    sim = "xsim" if uvm else a.sim or spec.get("sim", "icarus")
    caught = 0
    for m in mutants:
        bspec = spec["benches"][m["bench"]]
        with tempfile.TemporaryDirectory(prefix=f"mut_{a.ip}_{m['id']}_") as td:
            troot = Path(td)
            for d in ("rtl", "dv", "lint"):
                shutil.copytree(REPO / d, troot / d, ignore=shutil.ignore_patterns("__pycache__"))
            for d in ("vendor", "docs"):             # không đổi nên không chép; docs chứa vector chuẩn mà sequence đọc
                (troot / d).symlink_to(REPO / d)
            for extra in spec.get("copy", []):      # thư mục khác mà test cần (ví dụ ảnh ROM của test mức SoC)
                shutil.copytree(REPO / extra, troot / extra, ignore=shutil.ignore_patterns("__pycache__"))
            tgt = troot / m["file"]
            src = tgt.read_text(encoding="utf-8")
            if src.count(m["from"]) != 1:
                print(f"[ERR ] {m['id']}: chuỗi 'from' xuất hiện {src.count(m['from'])} lần trong {m['file']}")
                continue
            tgt.write_text(src.replace(m["from"], m["to"]), encoding="utf-8")
            res = []
            build_err = False
            if uvm:
                ucfg = uvmflow.load(a.ip, troot)
                full = uvmflow.plan(a.ip, ucfg, "full", None, None)
                want = m.get("tests", bspec.get("tests"))
                runs = [(c, q) for c in m.get("configs", bspec["configs"]) for cc, q in full
                        if cc == c and (want is None or q in want)]
                if not runs:
                    print(f"[ERR     ] {m['id']}: không có sequence nào để chạy")
                    continue
                rr = uvmflow.run_plan(a.ip, runs, ucfg, root=troot, quiet=True,
                                      out=troot / "build" / "uvm" / a.ip,      # cùng độ sâu với chạy thường
                                      stop_first=not a.no_fail_fast)
                build_err = any(r["status"] == "BUILD" for r in rr)
                res = [f"{r['config']}:{r['seq']}:{'0P/1F' if r['status'] == 'FAIL' else '1P/0F'}" for r in rr]
                res = [r for r in res if r.endswith("/1F")][:3] or [f"{len(rr)} seq:{len(rr)}P/0F"]
            for c in ([] if uvm else m.get("configs", bspec["configs"])):
                ok, bad, fails = run_one(a.ip, m["bench"], sim, c, bspec["tests"], root=troot,
                                         build_root=troot / "build" / "sim" / a.ip, quiet=True,   # cùng độ sâu thư mục như chạy thường (đường dẫn tương đối của InitFile)
                                         extra_env=mutation_extra_env(a.no_fail_fast))
                res.append(f"{c}:{ok}P/{bad}F")
                if any("build lỗi" in str(f) for f in fails):
                    build_err = True                # build hỏng KHÔNG phải là test bắt được mutant
                    break
                if bad:
                    break                           # đã bắt được, không cần chạy cấu hình còn lại
            if build_err:
                print(f"[ERR     ] {m['id']} [{m['bench']}] build mutant lỗi (không tính là bắt được): {m.get('note', '')}")
                continue
            hit = any(not r.endswith("/0F") for r in res)
            caught += (not hit) if is_control(m) else hit
            verdict = "BẮT ĐƯỢC" if hit else "LỌT"
            print(f"[{verdict:8s}] {m['id']} [{m['bench']}] ({' '.join(res)}) {m.get('note', '')}")
    n = len(mutants)
    n_ctl = sum(map(is_control, mutants))
    print(f"Tổng: {caught}/{n} mutant đúng kỳ vọng ({n - n_ctl} phải bị bắt, {n_ctl} đối chứng phải LỌT)")
    append_summary(a.ip, {
        "time": dt.datetime.now().isoformat(timespec="seconds"), "commit": git_rev(), "ip": a.ip,
        "bench": "-", "suite": "mutation", "sim": sim, "sim_version": tool_version(sim), "config": "-",
        "params": "-", "pass": caught, "fail": n - caught,
        "status": "PASS" if caught == n else "FAIL", "seconds": "",
        "cmd": "util/flow/simflow.py " + " ".join(sys.argv[1:])})
    return 0 if caught == n else 1


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("sim"); s.add_argument("ip"); s.add_argument("--suite", default="regress")
    s.add_argument("--bench"); s.add_argument("--sim"); s.add_argument("--config")
    s.add_argument("--test", action="append"); s.add_argument("--seed", type=int)
    r = sub.add_parser("regress"); r.add_argument("--suite", default="regress"); r.add_argument("--seed", type=int)
    m = sub.add_parser("mutate"); m.add_argument("ip"); m.add_argument("--id", action="append")
    m.add_argument("--sim"); m.add_argument("--no-fail-fast", action="store_true")
    f = sub.add_parser("frun"); f.add_argument("args", nargs=argparse.REMAINDER)
    a = ap.parse_args()
    return {"frun": cmd_frun, "sim": cmd_sim, "regress": cmd_regress, "mutate": cmd_mutate}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())
