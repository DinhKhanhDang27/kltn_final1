#!/usr/bin/env bash
# Kiểm phiên bản tool so với tools/versions.yml (CLAUDE.md, quy tắc hạ tầng 8). Exit 1 nếu có tool lệch/thiếu.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/env.sh" >/dev/null
VB=$(ls -d "$HOME"/tools/verible*/bin 2>/dev/null | head -1); [ -n "$VB" ] && export PATH=$PATH:$VB
python3 - "$ROOT/tools/versions.yml" <<'PY'
import subprocess, sys, yaml
tools = yaml.safe_load(open(sys.argv[1]))["tools"]
bad = 0
for name, t in tools.items():
    try:
        out = subprocess.run(t["cmd"], shell=True, capture_output=True, text=True, timeout=60)
        txt = out.stdout + out.stderr
    except Exception as e:
        txt = str(e)
    ok = t["expect"] in txt
    bad += not ok
    first = next((l.strip() for l in txt.splitlines() if l.strip()), "(không có đầu ra)")
    if not ok:
        print(f"[LỆCH] {name:13s} cần '{t['expect']}', có: {first[:70]}")
print(f"Tool: {len(tools) - bad}/{len(tools)} đúng phiên bản" + ("" if not bad else " → xem tools/versions.yml"))
sys.exit(1 if bad else 0)
PY
