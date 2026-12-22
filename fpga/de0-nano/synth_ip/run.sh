#!/usr/bin/env bash
# Tổng hợp Quartus cho các IP ngoại vi: LE, FF, M9K, Fmax (số liệu cho ngân sách SoC, BLK-SOC-001 TBD-SOC-003).
#   sv2v → Quartus Prime Lite 24.1, EP4CE22F17C6, ràng buộc 50 MHz cho clk_i (D27) và 10 MHz cho TCK,
#   Fmax ở Slow 1200mV 85C, mọi cổng là VIRTUAL_PIN. Danh sách file lấy từ manifest qua ipgen (D24).
#   Ngoại lệ: cấu hình sysdbg_vjtag dùng file chỉ-FPGA ngoài manifest (D74, TBD-002 của BLK-SYSDBG-001).
# Chạy: source env.sh && bash fpga/de0-nano/synth_ip/run.sh [tên_cấu_hình ...]
#   → results/syn_fpga/ip_summary.csv và results/syn_fpga/<tên>_hier.txt (kèm commit, phiên bản Quartus, lệnh)
set -eu
cd "$(dirname "$0")"
ROOT=../../..
IPGEN="python3 $ROOT/util/ipgen/ipgen.py files --abs"
mkdir -p conv
REV=$(git -C "$ROOT" rev-parse --short HEAD)$(git -C "$ROOT" status --porcelain -- rtl dv lint vendor | grep -q . && echo -dirty || true)
QV=$(quartus_sh --version | grep -oE "[0-9.]+std[.0-9]* Build [0-9]+" | head -1)

# tên | IP | top | tham số HDL | clock (clk_i[,clk_tck_i]) | file ngoài manifest (tùy chọn, đường dẫn từ gốc repo)
CFGS=(
  "uart|uart|uart||clk_i|"
  "gpio|gpio|gpio||clk_i|"
  "timer|timer|timer||clk_i|"
  "sysctrl|sysctrl|sysctrl||clk_i|"
  "sysdbg_dtm|sysdbg|sysdbg_dtm||clk_i,clk_tck_i|"
  "sysdbg_vjtag|sysdbg|sysdbg_vjtag_altera||none|rtl/sysdbg/sysdbg_vjtag_altera.sv"
  "axi_xbar_soc|axi_xbar|axi_xbar||clk_i|"
  "axi_xbar_nob|axi_xbar|axi_xbar|BurstEn=0,MaxOutstanding=1|clk_i|"
  "axi_apb_bridge|axi_apb_bridge|axi_apb_bridge||clk_i|"
  "dma|dma|dma||clk_i|"
  "intmap|intmap|intmap||clk_i|"
  "obi_axi_bridge|obi_axi_bridge|obi_axi_bridge||clk_i|"
  "ibex_wrapper|ibex_wrapper|ibex_wrapper||clk_i|"
  "axi_mem_sram|axi_mem|axi_mem|DepthWords=16384,ReadOnly=0|clk_i|"
  "axi_mem_rom|axi_mem|axi_mem|DepthWords=2048,ReadOnly=1|clk_i|"
)
SEL=("$@")

S=$ROOT/results/syn_fpga/ip_summary.csv; mkdir -p "$(dirname "$S")"
[ -f "$S" ] || echo "time,commit,design,top,params,device,quartus,clk_constraint_mhz,le,registers,memory_bits,m9k,fmax_slow85c_mhz,cmd" > "$S"
for c in "${CFGS[@]}"; do
  IFS='|' read -r name ip top params clocks extra <<< "$c"
  if [ ${#SEL[@]} -gt 0 ] && [[ ! " ${SEL[*]} " =~ " $name " ]]; then continue; fi
  if [ -n "$extra" ]; then files="$ROOT/$extra"; else files=$($IPGEN $ip | tr '\n' ' '); fi
  # thư mục include (mã vendor dùng `include "prim_assert.sv"`) lấy từ ipgen
  incs=$($IPGEN --format json $ip | python3 -c "import json,sys; print(' '.join('-I' + p for p in json.load(sys.stdin)['incdirs']))")
  # Ibex vendor (TBD-007): sv2v 0.0.13 lỗi cú pháp ở macro ASSERT của prim_sync_reqack.sv (chỉ dùng cho lockstep/cheriot,
  # không có trong cấu hình small); định nghĩa SYNTHESIS để tắt phần mô phỏng; bỏ hai file không dùng khi tổng hợp.
  defs=""
  if [ "$ip" = ibex_wrapper ]; then
    defs="-DSYNTHESIS"
    files=$(echo $files | tr ' ' '\n' | grep -vE 'prim_sync_reqack|prim_cdc_rand_delay' | tr '\n' ' ')
  fi
  sv2v --top=$top $defs $incs $files > conv/$name.v
  # Quartus không nhận khởi tạo không hằng ở khai báo biến (ibex_top gen_noscramble: unused_scramble_inputs); biến chỉ để
  # tránh cảnh báo "unused", bỏ phần khởi tạo trên bản đã chuyển (không sửa mã vendor).
  [ "$ip" = ibex_wrapper ] && sed -i -E 's/^(\s*reg unused_scramble_inputs) = .*;$/\1;/' conv/$name.v
  {
    echo "set_global_assignment -name FAMILY \"Cyclone IV E\""
    echo "set_global_assignment -name DEVICE EP4CE22F17C6"
    echo "set_global_assignment -name TOP_LEVEL_ENTITY $top"
    echo "set_global_assignment -name VERILOG_FILE conv/$name.v"
    [ "$clocks" != none ] && echo "set_global_assignment -name SDC_FILE $name.sdc"
    echo "set_global_assignment -name PROJECT_OUTPUT_DIRECTORY out_$name"
    for kv in ${params//,/ }; do echo "set_parameter -name ${kv%%=*} ${kv#*=}"; done
    echo "set_instance_assignment -name VIRTUAL_PIN ON -to *"
    for ck in ${clocks//,/ }; do [ "$ck" != none ] && echo "set_instance_assignment -name VIRTUAL_PIN OFF -to $ck"; done
  } > $name.qsf
  if [ "$clocks" != none ]; then
    {
      echo 'create_clock -name clk -period 20.000 [get_ports clk_i]'
      if [[ ",$clocks," == *,clk_tck_i,* ]]; then
        echo 'create_clock -name tck -period 100.000 [get_ports clk_tck_i]'
        echo 'set_clock_groups -asynchronous -group {clk} -group {tck}'
      fi
      echo 'derive_clock_uncertainty'
    } > $name.sdc
  fi
  quartus_sh --flow compile $top -c $name > out_$name.log 2>&1 || { echo "$name: LỖI, xem out_$name.log"; continue; }
  F=out_$name/$name.fit.summary
  le=$(grep "Total logic elements" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  rg=$(grep "Total registers" $F | grep -oE '[0-9]+')
  mb=$(grep "Total memory bits" $F | grep -oE '[0-9,]+ /' | tr -d ', /')
  m9=$(grep -E "^; M9Ks +;" out_$name/$name.fit.rpt | head -1 | grep -oE '; [0-9,]+ /' | tr -d '; ,/')
  fm=$(grep -A12 "Slow 1200mV 85C Model Fmax Summary" out_$name/$name.sta.rpt | grep -m1 MHz | awk -F';' '{gsub(/ MHz| /,"",$2); print $2}')
  [ -n "$fm" ] || fm="n/a"
  H=$ROOT/results/syn_fpga/${name}_hier.txt
  {
    echo "# GENERATED by fpga/de0-nano/synth_ip/run.sh — DO NOT EDIT"
    echo "# commit=$REV quartus=$QV top=$top params=$params cmd=fpga/de0-nano/synth_ip/run.sh $name"
    awk '/^; Fitter Resource Utilization by Entity/{f=1} f&&/^\+-/{n++} f{print} f&&n==3{exit}' out_$name/$name.fit.rpt
  } > "$H"
  echo "$name,$top,params=$params,LE=$le,FF=$rg,bits=$mb,M9K=$m9,Fmax=$fm"
  echo "$(date -Iseconds),$REV,$name,$top,\"$params\",EP4CE22F17C6,$QV,50,$le,$rg,$mb,$m9,$fm,fpga/de0-nano/synth_ip/run.sh" >> "$S"
done
