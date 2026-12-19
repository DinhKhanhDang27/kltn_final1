#!/usr/bin/env bash
# Sinh <tên>_spec.pdf từ <tên>_spec.md (hoặc SPEC.pdf từ SPEC.md của mã tham khảo/vendor) theo template chuẩn của đồ án (Pandoc → Typst).
# Dùng: bash docs/templates/spec/build_pdf.sh <đường/dẫn/<tên>_spec.md> [...]
#   → tạo <đường/dẫn/<tên>_spec.pdf> ngay cạnh file .md (cùng tên, đuôi .pdf)
# Yêu cầu: pandoc + typst trong env soc (source env.sh). Ảnh trong .md dùng đường dẫn
# tương đối so với file .md (SVG/PNG/JPG đều được).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
source "$ROOT/env.sh"
for md in "$@"; do
  md=$(realpath "$md"); dir=$(dirname "$md"); base=$(basename "$md" .md)
  tmp="$dir/.${base}.build.typ"
  mdtmp="$dir/.${base}.build.md"            # cùng thư mục để đường dẫn ảnh tương đối vẫn đúng
  python3 "$HERE/md_table_widths.py" "$md" "$mdtmp"
  # Đường dẫn style tính từ gốc dự án (typst --root) → luôn đúng dù .md nằm ở đâu
  pandoc "$mdtmp" -f markdown+pipe_tables+yaml_metadata_block -t typst \
    --template="$HERE/pandoc_spec.typst" -V style="/${HERE#$ROOT/}/spec_style.typ" \
    -o "$tmp"
  # Bảng: bỏ căn giữa (chữ trong ô căn trái), bảng có số cột nguyên thì cột cuối giãn hết bề ngang
  sed -i -E -e 's/align\(center\)\[#table\(/[#table(/' \
            -e 's/^( *)columns: ([0-9]+),$/\1columns: (auto,) * (\2 - 1) + (1fr,),/' "$tmp"
  typst compile --root "$ROOT" "$tmp" "$dir/$base.pdf"
  rm -f "$tmp" "$mdtmp"
  echo "OK: ${dir#$ROOT/}/$base.pdf ($(pdfinfo "$dir/$base.pdf" | awk '/^Pages/{print $2}') trang)"
done
