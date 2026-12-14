#!/usr/bin/env bash
# Mutation test cho padder/engine: mỗi mutant phải làm ít nhất 1 test FAIL.
# Chạy: bash mutation.sh   (cần source env.sh trước)
# Mỗi mutant chạy trên cả DOUBLE_BUF=1 và DOUBLE_BUF=0; bị bắt nếu FAIL ở ít nhất một cấu hình
# mà mutant có tác dụng (mutant asm_q chỉ có ở DB=1, mutant ld_word chỉ có ở DB=0).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
W=${MUT_DIR:-$(mktemp -d)}
# Lưu ý: không dùng '|' trong COCOTB_TEST_FILTER (Makefile cocotb đưa thẳng vào shell) → chạy từng test
TESTS=(test_all_lengths_0_200 test_hmac_rfc4231_and_cavp test_random_gaps_backpressure test_result_stall)
n=0; caught=0
while IFS='|' read -r file from to; do
  [ -z "$file" ] && continue
  n=$((n+1)); rm -rf "$W/m"; mkdir -p "$W/m"; cp "$HERE"/../../rtl/sha/*.sv "$W/m/"
  python3 - "$W/m/$file" "$from" "$to" <<'PY' || { echo "M$n: không áp được patch"; continue; }
import sys; p,a,b=sys.argv[1:]; s=open(p).read(); assert s.count(a)==1; open(p,'w').write(s.replace(a,b))
PY
  res=""; fails=0
  for db in 1 0; do
  for t in "${TESTS[@]}"; do
    r=$(cd "$HERE" && timeout 900 make TB=engine DOUBLE_BUF=$db RTL="$W/m" SIM_BUILD="$W/m/b$db" COCOTB_TEST_FILTER="$t" </dev/null 2>&1 | grep -oE 'PASS=[0-9]+ FAIL=[0-9]+' | tail -1)
    [ -z "$r" ] && r="KHÔNG CHẠY ĐƯỢC"
    res="$res db$db/$t:$r;"
    [[ "$r" =~ FAIL=[1-9] ]] && fails=$((fails+1))
  done
  done
  if [ $fails -gt 0 ]; then caught=$((caught+1)); v="BẮT ĐƯỢC"; else v="LỌT"; fi
  echo "M$n [$file] $v ($res): '$from' -> '$to'"
done <<'LIST'
sha256_padder.sv|      3'd2:    last_word = {s_tdata[31:16], 16'h8000};|      3'd2:    last_word = {s_tdata[31:16], 16'h0080};
sha256_padder.sv|  assign len_bits = {nbytes_q, 3'b000};|  assign len_bits = {1'b0, nbytes_q, 2'b00};
sha256_padder.sv|  assign nbytes_base = first_beat_q ? 61'(s_len_off) : nbytes_q;|  assign nbytes_base = first_beat_q ? 61'd0 : nbytes_q;
sha256_engine.sv|  assign core_in_valid = blk_valid && !(blk_last && pending);|  assign core_in_valid = blk_valid;
sha256_padder.sv|        S_PADZ: if (can_write && cnt_q == 5'd13) st <= S_LENH;|        S_PADZ: if (can_write && cnt_q == 5'd12) st <= S_LENH;
sha256_padder.sv|      else if (wr) asm_q <= {asm_q[14:0], wr_word};|      else if (wr) asm_q <= {wr_word, asm_q[15:1]};
sha256_core.sv|        if (LOAD_WORDS && ld_en && st != S_ROUND) w <= {ld_word, w[15:1]};|        if (LOAD_WORDS && ld_en && st != S_ROUND) w <= {w[14:0], ld_word};
sha256_padder.sv|        blk_first_q <= blk_last_q;   // sau block cuối thì message mới bắt đầu|        blk_first_q <= 1'b0;
sha256_engine.sv|      if (pop && cur_last_q) begin|      if (pop) begin
LIST
echo "Tổng: $caught/$n mutant bị bắt"
