#!/usr/bin/env bash
# vauto.sh — mở rộng AUTO của Emacs verilog-mode rồi định dạng bằng Verible (CLAUDE.md, quy tắc hạ tầng 4).
#
# Dùng:  util/vauto.sh <file.sv> [...]        sửa tại chỗ
#        util/vauto.sh --check <file.sv> [...] chỉ kiểm tra; exit 1 nếu file chưa ở trạng thái đã mở rộng + định dạng
#
# - Cấu hình verilog-mode lấy từ .dir-locals.el (sinh bởi util/ipgen/ipgen.py gen); batch mode phải bật
#   enable-local-variables = :all để Emacs áp dụng nó mà không hỏi.
# - Định dạng: verible-verilog-format với tham số mặc định (giống lowRISC/Ibex: chỉ --inplace).
# - Chạy 2 lần cho kết quả giống hệt (đã kiểm 2026-12-14).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/env.sh" >/dev/null
VF=$(command -v verible-verilog-format || ls "$HOME"/tools/verible*/bin/verible-verilog-format 2>/dev/null | head -1)
[ -x "$VF" ] || { echo "vauto: không tìm thấy verible-verilog-format" >&2; exit 2; }
command -v emacs >/dev/null || { echo "vauto: không tìm thấy emacs" >&2; exit 2; }

check=0
[ "${1:-}" = "--check" ] && { check=1; shift; }
[ $# -gt 0 ] || { sed -n 2,11p "$0"; exit 2; }

expand() {   # $1 = file (sửa tại chỗ)
  emacs --batch -Q \
    --eval '(setq enable-local-variables :all enable-dir-local-variables t)' \
    "$1" -f verilog-batch-auto >/dev/null 2>"$1.vauto.log" || { cat "$1.vauto.log" >&2; rm -f "$1.vauto.log"; return 1; }
  if grep -qiE "^(error|.*verilog-mode.*error)" "$1.vauto.log"; then cat "$1.vauto.log" >&2; rm -f "$1.vauto.log"; return 1; fi
  rm -f "$1.vauto.log"
  "$VF" --inplace "$1"
}

rc=0
for f in "$@"; do
  f=$(realpath "$f")
  if [ $check -eq 1 ]; then
    tmp=$(mktemp "$(dirname "$f")/.vauto_XXXX.sv")      # cùng thư mục để .dir-locals.el có hiệu lực
    cp "$f" "$tmp"
    if expand "$tmp" && cmp -s "$f" "$tmp"; then echo "[OK]    ${f#$ROOT/}"
    else echo "[STALE] ${f#$ROOT/} — chạy: util/vauto.sh ${f#$ROOT/}"; rc=1; fi
    rm -f "$tmp"
  else
    expand "$f" && echo "[AUTO]  ${f#$ROOT/}" || rc=1
  fi
done
exit $rc
