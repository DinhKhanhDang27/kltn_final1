#!/usr/bin/env python3
"""Tự chia độ rộng cột cho pipe table theo độ dài nội dung (dùng trong build_pdf.sh, trước pandoc).

Pandoc chia độ rộng cột theo số dấu '-' của dòng phân cách khi bảng có dòng dài. Template viết
'|---|---|' đều nhau nên mọi cột bằng nhau, cột nhiều chữ bị hẹp. Script này:
  - chỉ xử lý bảng có dòng phân cách đều (mọi ô cùng số dấu '-', không có ':'), để tôn trọng
    bảng mà người viết đã chủ động chỉnh độ rộng;
  - đặt số dấu '-' của mỗi cột tỉ lệ với độ dài trung bình của ô (có chặn dưới/trên).
Dùng: md_table_widths.py <vào.md> <ra.md>
"""
import re
import sys

SEP = re.compile(r"^\s*\|(\s*-{3,}\s*\|)+\s*$")


def cells(line: str) -> list[str]:
    s = line.strip()
    s = s[1:] if s.startswith("|") else s
    s = s[:-1] if s.endswith("|") else s
    out, cur, code = [], "", False
    for ch in s:                       # không tách ở '|' nằm trong `code`
        if ch == "`":
            code = not code
        if ch == "|" and not code:
            out.append(cur); cur = ""
        else:
            cur += ch
    out.append(cur)
    return [c.strip() for c in out]


def rewrite(lines: list[str]) -> list[str]:
    out = list(lines)
    i = 0
    while i < len(lines):
        if i > 0 and SEP.match(lines[i]) and lines[i - 1].lstrip().startswith("|"):
            dashes = [len(c) for c in cells(lines[i])]
            if len(set(dashes)) == 1:                       # dòng phân cách đều → tự chia
                rows = [cells(lines[i - 1])]
                j = i + 1
                while j < len(lines) and lines[j].lstrip().startswith("|"):
                    rows.append(cells(lines[j])); j += 1
                n = len(dashes)
                avg = []
                for k in range(n):
                    vals = [len(r[k]) for r in rows if k < len(r)]
                    # từ dài nhất (mã định danh, tên tín hiệu) không ngắt được → làm chặn dưới
                    longest = max((len(t) for r in rows if k < len(r) for t in r[k].replace("`", "").split()),
                                  default=4)
                    avg.append(max(sum(vals) / max(len(vals), 1), 1.15 * longest))
                tot = sum(avg) or 1
                w = [max(4, min(60, round(60 * a / tot))) for a in avg]   # 4..60 dấu, tổng ~60
                out[i] = "|" + "|".join("-" * x for x in w) + "|"
                i = j
                continue
        i += 1
    return out


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    text = open(src, encoding="utf-8").read().split("\n")
    open(dst, "w", encoding="utf-8").write("\n".join(rewrite(text)))
