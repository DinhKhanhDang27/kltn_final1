#!/usr/bin/env bash
# Tổng hợp Quartus cho primitive có bộ nhớ (FIFO...): kiểm tra suy ra khối M9K, đo LE/Fmax.
#   sv2v → Quartus Prime Lite 24.1, EP4CE115F29C7, ràng buộc 100 MHz, Fmax ở Slow 1200mV 85C,
#   mọi cổng là VIRTUAL_PIN. Danh sách file lấy từ manifest qua ipgen (D24).
# Chạy: source env.sh && [ONLY='arb_*'] bash fpga/de2-115/synth_prim/run.sh   → results/syn_fpga/prim_summary.csv
set -eu
cd "$(dirname "$0")"
ROOT=../../..
IPGEN="python3 $ROOT/util/ipgen/ipgen.py files --abs"
mkdir -p conv
REV=$(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" status --porcelain -- hw ':(exclude)hw/*/*/doc' | grep -q . && echo -dirty || true)
QV=$(quartus_sh --version | grep -oE "[0-9.]+std[.0-9]* Build [0-9]+" | head -1)

# tên | IP | top | tham số HDL (Tên=giá trị, cách nhau bằng dấu phẩy)
CFGS=(
  "fifo_w32d16|prim_fifo_sync|prim_fifo_sync|Width=32,Depth=16"
  "fifo_w32d256|prim_fifo_sync|prim_fifo_sync|Width=32,Depth=256"
  "fifo_w32d1024|prim_fifo_sync|prim_fifo_sync|Width=32,Depth=1024"
  "fifo_w256d4|prim_fifo_sync|prim_fifo_sync|Width=256,Depth=4"
  "arb_n4|prim_arb_rr|prim_arb_rr|N=4"
  "arb_n8|prim_arb_rr|prim_arb_rr|N=8"
  "arb_n16|prim_arb_rr|prim_arb_rr|N=16"
)

S=$ROOT/results/syn_fpga/prim_summary.csv; mkdir -p "$(dirname "$S")"
[ -f "$S" ] || echo "time,commit,design,top,params,device,quartus,clk_constraint_mhz,le,registers,memory_bits,m9k,fmax_slow85c_mhz,cmd" > "$S"
for c in "${CFGS[@]}"; do
  IFS='|' read -r name ip top params <<< "$c"
  [[ -z "${ONLY:-}" || "$name" == $ONLY ]] || continue   # ONLY='arb_*': chỉ chạy các cấu hình khớp mẫu
  sv2v --top=$top $($IPGEN $ip | tr '\n' ' ') > conv/$name.v
  {
    echo "set_global_assignment -name FAMILY \"Cyclone IV E\""
    echo "set_global_assignment -name DEVICE EP4CE115F29C7"
    echo "set_global_assignment -name TOP_LEVEL_ENTITY $top"
    echo "set_global_assignment -name VERILOG_FILE conv/$name.v"
    echo "set_global_assignment -name SDC_FILE $name.sdc"
    echo "set_global_assignment -name PROJECT_OUTPUT_DIRECTORY out_$name"
    for kv in ${params//,/ }; do echo "set_parameter -name ${kv%%=*} ${kv#*=}"; done
    echo "set_instance_assignment -name VIRTUAL_PIN ON -to *"
    echo "set_instance_assignment -name VIRTUAL_PIN OFF -to clk_i"
  } > $name.qsf
  printf 'create_clock -name clk -period 10.000 [get_ports clk_i]\nderive_clock_uncertainty\n' > $name.sdc
  quartus_sh --flow compile $top -c $name > out_$name.log 2>&1 || { echo "$name: LỖI, xem out_$name.log"; continue; }
  F=out_$name/$name.fit.summary
  le=$(grep "Total logic elements" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  rg=$(grep "Total registers" $F | grep -oE '[0-9]+')
  mb=$(grep "Total memory bits" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  m9=$(grep -E "^; M9Ks +;" out_$name/$name.fit.rpt | head -1 | grep -oE '; [0-9,]+ /' | tr -d '; ,/')
  fm=$(grep -A12 "Slow 1200mV 85C Model Fmax Summary" out_$name/$name.sta.rpt | grep -m1 MHz | awk -F';' '{gsub(/ MHz| /,"",$2); print $2}')
  echo "$name,$top,params=$params,LE=$le,FF=$rg,bits=$mb,M9K=$m9,Fmax=$fm"
  echo "$(date -Iseconds),$REV,$name,$top,\"$params\",EP4CE115F29C7,$QV,100,$le,$rg,$mb,$m9,$fm,fpga/de2-115/synth_prim/run.sh" >> "$S"
done
