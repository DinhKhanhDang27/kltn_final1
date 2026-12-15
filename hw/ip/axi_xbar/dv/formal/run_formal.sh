#!/usr/bin/env bash
# Chạy formal cho axi_xbar: sv2v (danh sách file từ manifest qua ipgen) → SBY. Dùng: bash run_formal.sh [task ...]
# Mặc định chạy mọi task. Kết quả ở build/formal/axi_xbar/ (không commit). Bọc ulimit và timeout để không tràn RAM.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../../../.." && pwd)
source "$ROOT/env.sh" >/dev/null
OUT="$ROOT/build/formal/axi_xbar"
mkdir -p "$OUT"
sv2v --top=axi_xbar $(python3 "$ROOT/util/ipgen/ipgen.py" files --abs axi_xbar | tr '\n' ' ') > "$OUT/axi_xbar_conv.v"
cp "$HERE/axi_xbar_formal.v" "$HERE/axi_xbar_formal.sby" "$OUT/"
cd "$OUT"
( ulimit -v 8000000; timeout "${FORMAL_TIMEOUT:-1500}" sby -f axi_xbar_formal.sby "$@" )
