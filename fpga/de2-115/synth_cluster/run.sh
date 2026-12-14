#!/usr/bin/env bash
# Tổng hợp Quartus cho IP sha256_cluster: LE, bộ nhớ (M9K), Fmax theo NumCores / độ sâu FIFO vào.
#   sv2v → Quartus Prime Lite 24.1, EP4CE115F29C7, ràng buộc 100 MHz, Fmax ở Slow 1200mV 85C,
#   mọi cổng là VIRTUAL_PIN. Danh sách file lấy từ manifest qua ipgen (D24), tham số truyền qua set_parameter.
# Chạy: source env.sh && bash fpga/de2-115/synth_cluster/run.sh [tên_cấu_hình ...]
#   → results/syn_fpga/cluster_summary.csv (mỗi dòng ghi commit, phiên bản Quartus, lệnh)
set -eu
cd "$(dirname "$0")"
ROOT=../../..
IPGEN="python3 $ROOT/util/ipgen/ipgen.py files --abs"
mkdir -p conv
REV=$(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" status --porcelain -- hw ':(exclude)hw/*/*/doc' | grep -q . && echo -dirty || true)
QV=$(quartus_sh --version | grep -oE "[0-9.]+std[.0-9]* Build [0-9]+" | head -1)
TOP=sha256_cluster

# tên | tham số HDL (Tên=giá trị, cách nhau bằng dấu phẩy)
CFGS=(
  "cluster_n1|NumCores=1"
  "cluster_n2|NumCores=2"
  "cluster_n4|NumCores=4"
  "cluster_n2_in16|NumCores=2,InFifoDepth=16,ResFifoDepth=4,CpuFifoDepth=4"
)
SEL=("$@")

S=$ROOT/results/syn_fpga/cluster_summary.csv; mkdir -p "$(dirname "$S")"
[ -f "$S" ] || echo "time,commit,design,top,params,device,quartus,clk_constraint_mhz,le,registers,memory_bits,m9k,fmax_slow85c_mhz,cmd" > "$S"
sv2v --top=$TOP $($IPGEN sha256_cluster | tr '\n' ' ') > conv/$TOP.v
for c in "${CFGS[@]}"; do
  IFS='|' read -r name params <<< "$c"
  if [ ${#SEL[@]} -gt 0 ] && [[ ! " ${SEL[*]} " =~ " $name " ]]; then continue; fi
  {
    echo "set_global_assignment -name FAMILY \"Cyclone IV E\""
    echo "set_global_assignment -name DEVICE EP4CE115F29C7"
    echo "set_global_assignment -name TOP_LEVEL_ENTITY $TOP"
    echo "set_global_assignment -name VERILOG_FILE conv/$TOP.v"
    echo "set_global_assignment -name SDC_FILE $name.sdc"
    echo "set_global_assignment -name PROJECT_OUTPUT_DIRECTORY out_$name"
    for kv in ${params//,/ }; do echo "set_parameter -name ${kv%%=*} ${kv#*=}"; done
    echo "set_instance_assignment -name VIRTUAL_PIN ON -to *"
    echo "set_instance_assignment -name VIRTUAL_PIN OFF -to clk_i"
  } > $name.qsf
  printf 'create_clock -name clk -period 10.000 [get_ports clk_i]\nderive_clock_uncertainty\n' > $name.sdc
  quartus_sh --flow compile $TOP -c $name > out_$name.log 2>&1 || { echo "$name: LỖI, xem out_$name.log"; continue; }
  F=out_$name/$name.fit.summary
  le=$(grep "Total logic elements" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  rg=$(grep "Total registers" $F | grep -oE '[0-9]+')
  mb=$(grep "Total memory bits" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  m9=$(grep -E "^; M9Ks +;" out_$name/$name.fit.rpt | head -1 | grep -oE '; [0-9,]+ /' | tr -d '; ,/')
  fm=$(grep -A12 "Slow 1200mV 85C Model Fmax Summary" out_$name/$name.sta.rpt | grep -m1 MHz | awk -F';' '{gsub(/ MHz| /,"",$2); print $2}')
  echo "$name,$TOP,params=$params,LE=$le,FF=$rg,bits=$mb,M9K=$m9,Fmax=$fm"
  echo "$(date -Iseconds),$REV,$name,$TOP,\"$params\",EP4CE115F29C7,$QV,100,$le,$rg,$mb,$m9,$fm,fpga/de2-115/synth_cluster/run.sh" >> "$S"
done
