#!/usr/bin/env bash
# Dựng mô phỏng Ibex Simple System (Verilator) cho baseline SHA-256 phần mềm.
# Dùng: bash build_sim.sh <tên> <cấu hình ibex_configs.yaml> [--Param=Val ...]
#   ví dụ: bash build_sim.sh small small
#          bash build_sim.sh small_zbb small --RV32B=ibex_pkg::RV32BBalanced
# Kết quả: build/ibex_ss_<tên>/sim-verilator/Vibex_simple_system
# Ghi chú: Verilator 5.054 mới hơn bản Ibex kiểm thử → thêm -Wno-fatal vào config.mk
#          trong thư mục build (không sửa vendor/ibex).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
name=$1; cfg=$2; shift 2
source "$ROOT/env.sh"
E=$HOME/tools/mamba/envs/soc          # libelf (elfutils, conda-forge) — không cần sudo
export CPATH=$E/include LIBRARY_PATH=$E/lib LD_LIBRARY_PATH=$E/lib
B=$ROOT/build/ibex_ss_$name
cd "$ROOT/vendor/ibex"
opts=$(python3 util/ibex_config.py "$cfg" fusesoc_opts)
fusesoc --cores-root=. run --target=sim --setup --build-root "$B" \
  lowrisc:ibex:ibex_simple_system $opts "$@"
S=$B/lowrisc_ibex_ibex_simple_system_0/sim-verilator
grep -q -- "-Wno-fatal" "$S/config.mk" || echo 'VERILATOR_OPTIONS += -Wno-fatal' >> "$S/config.mk"
make -C "$S" -j"$(nproc)" MAKE_OPTIONS=-j"$(nproc)"
mkdir -p "$B/sim-verilator"
ln -sf "$S/Vibex_simple_system" "$B/sim-verilator/Vibex_simple_system"
echo "OK: $B/sim-verilator/Vibex_simple_system  (cfg=$cfg $*)"
