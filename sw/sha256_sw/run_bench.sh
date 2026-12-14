#!/usr/bin/env bash
# Baseline SHA-256 phần mềm trên Ibex: ma trận cấu hình Ibex × ISA × mức tối ưu.
# Dùng: bash run_bench.sh   → in bảng + ghi results/sw/sha256_sw/summary.csv
# Mỗi lần chạy: kiểm NIST 81 vector, đo cycle/block (hàm nén) và sha256() 16 KB bằng mcycle.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$HERE/../..
source "$ROOT/env.sh"
export LD_LIBRARY_PATH=$HOME/tools/mamba/envs/soc/lib

# tên sim | cấu hình ibex_configs.yaml | tham số ghi đè | -march
CFGS=(
  "small|small||rv32imc_zicsr"
  "small_zbb|small|--RV32B=ibex_pkg::RV32BBalanced|rv32imc_zicsr_zbb"
  "maxperf|maxperf||rv32imc_zicsr"
  "maxperf_zbb|maxperf|--RV32B=ibex_pkg::RV32BBalanced|rv32imc_zicsr_zbb"
)
OPTS=(-O2 -O3 -Os)

OUTCSV=$ROOT/results/sw/sha256_sw/summary.csv; mkdir -p "$(dirname "$OUTCSV")"
echo "ibex_cfg,march,opt,nist_pass,compress_cyc_per_blk,cyc_per_byte,hash16k_cyc,compress_text_bytes" > "$OUTCSV"
for c in "${CFGS[@]}"; do
  IFS='|' read -r sim cfg ovr march <<< "$c"
  SIMBIN=$ROOT/build/ibex_ss_$sim/sim-verilator/Vibex_simple_system
  [ -x "$SIMBIN" ] || bash "$ROOT/sw/ibex_ss/build_sim.sh" "$sim" "$cfg" $ovr > "$ROOT/build/ibex_$sim.log" 2>&1
  for o in "${OPTS[@]}"; do
    out=$ROOT/build/sw/sha_${sim}${o}
    make -s -C "$HERE" ARCH="$march" OPT="$o" OUT="$out" > /dev/null
    run=$out/run; rm -rf "$run"; mkdir -p "$run"
    (cd "$run" && timeout 900 "$SIMBIN" +ibex_tracer_enable=0 --meminit=ram,"$out/sha_bench.elf" > sim.out 2>&1)
    L=$run/ibex_simple_system.log
    pass=$(grep -oE 'NIST_PASS [0-9]+/[0-9]+' "$L" | cut -d' ' -f2)
    cpb100=$(grep -oE 'COMPRESS_CYC_PER_BLK_x100 [0-9]+' "$L" | cut -d' ' -f2)
    h16=$(grep -oE 'HASH len=16384 cyc=[0-9]+' "$L" | grep -oE '[0-9]+$')
    szhex=$(riscv-none-elf-nm -S "$out/sha_bench.elf" | awk '$4=="sha256_compress"{print $2}')
    sz=$((16#$szhex))
    row=$(python3 -c "print(f'$sim,$march,$o,$pass,{$cpb100/100:.1f},{$cpb100/100/64:.2f},$h16,$sz')")
    echo "$row" | tee -a "$OUTCSV"
  done
done
