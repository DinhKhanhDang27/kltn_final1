"""Đo chữ bằng chính font dùng khi dựng PDF (Pillow + Noto Sans / DejaVu Sans Mono) và tính kích thước nút (D82)."""
from __future__ import annotations

import math
import subprocess
from functools import lru_cache
from pathlib import Path

import yaml
from PIL import ImageFont

from model import Node, Spec

HERE = Path(__file__).resolve().parent


@lru_cache(maxsize=1)
def load_style() -> dict:
    return yaml.safe_load((HERE / "style.yml").read_text(encoding="utf-8"))


@lru_cache(maxsize=None)
def font_file(kind: str) -> str:
    st = load_style()["fonts"]
    pattern = {"sans": st["sans"], "bold": st["sans"] + ":bold", "mono": st["mono"]}[kind]
    out = subprocess.run(["fc-match", "-f", "%{file}", pattern], capture_output=True, text=True, check=True).stdout
    if not out or not Path(out).is_file():
        raise RuntimeError(f"không tìm thấy font cho '{pattern}' (cài Noto Sans và DejaVu Sans Mono)")
    return out


@lru_cache(maxsize=None)
def _font(kind: str) -> ImageFont.FreeTypeFont:
    # Layout.BASIC (không kerning) để kết quả đo giống nhau trên mọi máy; sai khác với raqm < 1,5%, đã nằm trong hệ số an toàn
    return ImageFont.truetype(font_file(kind), 200, layout_engine=ImageFont.Layout.BASIC)


def text_width(text: str, size: float, kind: str = "sans") -> float:
    """Bề rộng chữ (đơn vị = pt tại kích thước tự nhiên), đã nhân hệ số an toàn."""
    if not text:
        return 0.0
    return _font(kind).getlength(text) * size / 200.0 * load_style()["fonts"]["safety"]


def line_height(size: float) -> float:
    return size * load_style()["fonts"]["line_height"]


def wrap(text: str, max_w: float, size: float, kind: str = "sans") -> list[str]:
    """Xuống dòng tại khoảng trắng; từ dài hơn max_w được giữ nguyên trên một dòng riêng."""
    lines: list[str] = []
    for para in text.split("\n"):
        cur = ""
        for word in para.split(" "):
            trial = word if not cur else cur + " " + word
            if cur and text_width(trial, size, kind) > max_w:
                lines.append(cur)
                cur = word
            else:
                cur = trial
        lines.append(cur)
    return lines


def ceil_to(v: float, step: float) -> float:
    return math.ceil(v / step - 1e-9) * step


def size_node(node: Node) -> None:
    """Tính kích thước nút từ chữ đo thật, cổng và nhãn cổng (DGM-FIT, DGM-PORT)."""
    st = load_style()
    sz, sp = st["sizes"], st["spacing"]
    node.label_lines = wrap(node.label, sp["node_max_text_w"], sz["node"], "bold")
    subkind = "mono" if node.mono else "sans"
    node.sub_lines = [ln for s in node.sub for ln in wrap(s, sp["node_max_text_w"], sz["sub"], subkind)]
    label_w = max((text_width(ln, sz["node"], "bold") for ln in node.label_lines), default=0)
    sub_w = max((text_width(ln, sz["sub"], subkind) for ln in node.sub_lines), default=0)
    node.text_w = max(label_w, sub_w)
    by_side = {s: [p for p in node.ports if p.side == s] for s in ("west", "east", "north", "south")}
    for p in node.ports:
        p.label_w = text_width(p.label, sz["port"]) if p.label else 0.0
    # nhãn cổng bắc/nam nằm trong nút, sát viền: chừa một dải (14 pt) trên hoặc dưới vùng chữ
    node.top_extra = 14.0 if any(p.label for p in by_side["north"]) else 0.0
    node.bottom_extra = 14.0 if any(p.label for p in by_side["south"]) else 0.0
    node.header_h = ceil_to(node.top_extra + sp["pad_y"] * 2 + len(node.label_lines) * line_height(sz["node"])
                            + len(node.sub_lines) * line_height(sz["sub"]), sp["grid"])
    ww = max((p.label_w for p in by_side["west"]), default=0.0)
    we = max((p.label_w for p in by_side["east"]), default=0.0)
    port_gap = 12 if (ww and we) else 0
    width = max(node.text_w + 2 * sp["pad"], ww + we + port_gap + 2 * sp["pad"])
    node.ns_pitch = max([sp["ns_pitch_min"]] + [p.label_w + 8 for p in by_side["north"] + by_side["south"]])
    npw = max(len(by_side["north"]), len(by_side["south"]))
    if npw:
        width = max(width, (npw - 1) * node.ns_pitch + 2 * sp["port_margin"] + 2 * node.ns_pitch / 2)
    side_n = max(len(by_side["west"]), len(by_side["east"]))
    node.ew_free = node.bar and bool(side_n) and not any(p.label or p.auto for p in by_side["west"] + by_side["east"])
    if node.ew_free:
        need = (side_n - 1) * sp["port_pitch"] + 2 * sp["port_margin"]
        height = max(node.header_h + node.bottom_extra, need)
    else:
        port_area = (side_n * sp["port_pitch"] + sp["port_margin"]) if side_n else 0
        height = node.header_h + port_area + node.bottom_extra
    g = sp["grid"]
    node.w = ceil_to(width, g)
    node.h = ceil_to(height, g)
    if node.fixed_w is not None:
        node.w = node.fixed_w
    if node.fixed_h is not None:
        node.h = node.fixed_h


def size_spec(spec: Spec) -> None:
    st = load_style()
    sz = st["sizes"]
    for n in spec.nodes.values():
        size_node(n)
    for g in spec.groups.values():
        g.label_w = text_width(g.label, sz["group"], "bold")
        for q in g.pins:
            q.label_w = text_width(q.label, sz["port"])
    for e in spec.edges:
        if e.label:
            e.label_w = text_width(e.label, sz["edge"]) + 2 * st["spacing"]["label_pad"]
            e.label_h = line_height(sz["edge"]) + 2 * st["spacing"]["label_pad"]
