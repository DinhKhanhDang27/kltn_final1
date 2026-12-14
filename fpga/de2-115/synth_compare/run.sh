#!/usr/bin/env bash
# So sánh các lõi/engine SHA-256 trên CÙNG một quy trình:
#   sv2v (SV → Verilog 2005)  →  Quartus Prime Lite 24.1, EP4CE115F29C7, ràng buộc 100 MHz
#   Fmax đọc ở corner Slow 1200mV 85C. Toàn bộ port dùng VIRTUAL_PIN (không tốn chân FPGA).
# Chạy: source env.sh && bash run.sh      → in bảng và ghi results.csv
set -eu
cd "$(dirname "$0")"
ROOT=../../..
IPGEN="python3 $ROOT/util/ipgen/ipgen.py files --abs"   # file của đồ án lấy từ manifest (D24)
SW=$ROOT/docs/references/opensource/secworks_sha256/src/rtl
OT=$ROOT/docs/references/opensource/opentitan_hmac/hw/ip/prim/rtl
mkdir -p conv
REV=$(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" status --porcelain -- hw ':(exclude)hw/*/*/doc' | grep -q . && echo -dirty || true)
QV=$(quartus_sh --version | grep -oE "[0-9.]+std[.0-9]* Build [0-9]+" | head -1)

# name | top | sv2v args
CFGS=(
  "ours_core|sha256_core|$($IPGEN sha256 | tr '\n' ' ')"
  "ours_engine|sha256_engine|$($IPGEN sha256 | tr '\n' ' ')"
  "ours_engine_db0|sha256_engine|$($IPGEN sha256 | tr '\n' ' ')"
  "secworks_core|sha256_core|$SW/sha256_core.v $SW/sha256_w_mem.v $SW/sha256_k_constants.v"
  "secworks_pad|sha256_core_with_final_padding|$SW/sha256_core_with_final_padding.v $SW/sha256_final_padding.v $SW/sha256_core.v $SW/sha256_w_mem.v $SW/sha256_k_constants.v"
  "ot_sha2_mm0|prim_sha2|-DSYNTHESIS -I$OT $OT/prim_sha2_pkg.sv $OT/prim_sha2_pad.sv $OT/prim_sha2.sv"
  "ot_sha2_mm1|prim_sha2|-DSYNTHESIS -I$OT $OT/prim_sha2_pkg.sv $OT/prim_sha2_pad.sv $OT/prim_sha2.sv"
)

echo "name,top,LE,registers,fmax_mhz" > results.csv
for c in "${CFGS[@]}"; do
  IFS='|' read -r name top src <<< "$c"
  if [[ $name == secworks_* ]]; then
    cat $src > conv/$name.v          # Verilog 2001 thuần: Quartus đọc trực tiếp (sv2v không parse được 096'h0)
  else
    sv2v --top=$top $src > conv/$name.v
  fi
  {
    echo "set_global_assignment -name FAMILY \"Cyclone IV E\""
    echo "set_global_assignment -name DEVICE EP4CE115F29C7"
    echo "set_global_assignment -name TOP_LEVEL_ENTITY $top"
    echo "set_global_assignment -name VERILOG_FILE conv/$name.v"
    echo "set_global_assignment -name SDC_FILE $name.sdc"
    echo "set_global_assignment -name PROJECT_OUTPUT_DIRECTORY out_$name"
    [ "$name" = ot_sha2_mm1 ] && echo "set_parameter -name MultimodeEn 1"
    [ "$name" = ot_sha2_mm0 ] && echo "set_parameter -name MultimodeEn 0"
    [ "$name" = ours_engine ]     && echo "set_parameter -name DoubleBuf 1"
    [ "$name" = ours_engine_db0 ] && echo "set_parameter -name DoubleBuf 0"
    echo "set_instance_assignment -name VIRTUAL_PIN ON -to *"
  } > $name.qsf
  clk=clk; [[ $name == ot_* || $name == ours_* ]] && clk=clk_i
  printf 'create_clock -name clk -period 10.000 [get_ports %s]\nderive_clock_uncertainty\n' $clk > $name.sdc
  # clock không được là virtual pin
  echo "set_instance_assignment -name VIRTUAL_PIN OFF -to $clk" >> $name.qsf
  quartus_sh --flow compile $top -c $name > out_$name.log 2>&1 || { echo "$name: LỖI, xem out_$name.log"; continue; }
  le=$(grep "Total logic elements" out_$name/$name.fit.summary | grep -oE '[0-9,]+ /' | tr -d ', /')
  rg=$(grep "Total registers" out_$name/$name.fit.summary | grep -oE '[0-9]+')
  fm=$(grep -A12 "Slow 1200mV 85C Model Fmax Summary" out_$name/$name.sta.rpt | grep -m1 MHz | awk -F';' '{gsub(/ MHz| /,"",$2); print $2}')
  echo "$name,$top,$le,$rg,$fm" | tee -a results.csv
  # P0.8: kết quả kèm commit + phiên bản tool, cộng dồn qua các lần chạy
  S=$ROOT/results/syn_fpga/summary.csv; mkdir -p "$(dirname "$S")"
  [ -f "$S" ] || echo "time,commit,design,top,device,quartus,clk_constraint_mhz,le,registers,fmax_slow85c_mhz,cmd" > "$S"
  echo "$(date -Iseconds),$REV,$name,$top,EP4CE115F29C7,$QV,100,$le,$rg,$fm,fpga/de2-115/synth_compare/run.sh" >> "$S"
done
