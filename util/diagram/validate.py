"""Kiểm ràng buộc hình học độc lập với ELK (D82). Mã lỗi DGM-* cố định, ghi trong docs/templates/diagram/STYLE.md."""
from __future__ import annotations

from dataclasses import dataclass

from layout import Geometry
from metrics import load_style, text_width
from model import Edge, Rect, Spec

EPS = 0.51


@dataclass
class Issue:
    code: str
    severity: str          # "error" | "warn"
    msg: str

    def __str__(self) -> str:
        return f"[{self.severity.upper():5s}] {self.code}: {self.msg}"


def _segments(e: Edge):
    return list(zip(e.points[:-1], e.points[1:]))


def _is_h(a, b) -> bool:
    return abs(a[1] - b[1]) < 0.01


def _is_v(a, b) -> bool:
    return abs(a[0] - b[0]) < 0.01


def _seg_hits_rect(a, b, r: Rect, shrink: float = 0.5) -> bool:
    """Đoạn trực giao cắt phần trong của hình chữ nhật (co lại shrink để cho phép chạm viền)."""
    x0, x1 = sorted((a[0], b[0]))
    y0, y1 = sorted((a[1], b[1]))
    return x1 > r.x + shrink and x0 < r.right - shrink and y1 > r.y + shrink and y0 < r.bottom - shrink


def check_orthogonal(spec: Spec) -> list[Issue]:
    out = []
    for e in spec.edges:
        for a, b in _segments(e):
            if not (_is_h(a, b) or _is_v(a, b)):
                out.append(Issue("DGM-ORTHO", "error", f"cạnh {e.id}: đoạn chéo {a}→{b}"))
    return out


def _dir_of(a, b) -> str:
    if _is_h(a, b):
        return "east" if b[0] > a[0] else "west"
    return "south" if b[1] > a[1] else "north"


OPPOSITE = {"east": "west", "west": "east", "north": "south", "south": "north"}


def check_arrows(spec: Spec) -> list[Issue]:
    st = load_style()["spacing"]
    ports = spec.ports()
    out = []
    for e in spec.edges:
        if len(e.points) < 2:
            out.append(Issue("DGM-ARROW", "error", f"cạnh {e.id}: không có đoạn nào"))
            continue
        dst, src = ports[e.dst], ports[e.src]
        a, b = e.points[-2], e.points[-1]
        want = dst.side if dst.inner else OPPOSITE[dst.side]   # cổng nút phía tây ⇒ đoạn cuối chạy sang đông; chân nhóm thì ngược lại
        if _is_h(a, b) or _is_v(a, b):
            if _dir_of(a, b) != want:
                out.append(Issue("DGM-ARROW", "error",
                                 f"cạnh {e.id}: mũi tên vào cổng {dst.id} ({dst.side}) nhưng đoạn cuối hướng {_dir_of(a, b)}"))
            tail = abs(a[0] - b[0]) + abs(a[1] - b[1])
            if tail < st["min_tail"] - EPS:
                out.append(Issue("DGM-ARROW", "error", f"cạnh {e.id}: đoạn cuối {tail:.1f} < {st['min_tail']} (mũi tên đè góc)"))
        if abs(b[0] - dst.x) > EPS or abs(b[1] - dst.y) > EPS:
            out.append(Issue("DGM-ARROW", "error", f"cạnh {e.id}: không kết thúc đúng tại cổng {dst.id}"))
        a0, b0 = e.points[0], e.points[1]
        if abs(a0[0] - src.x) > EPS or abs(a0[1] - src.y) > EPS:
            out.append(Issue("DGM-ARROW", "error", f"cạnh {e.id}: không bắt đầu đúng tại cổng {src.id}"))
        src_want = OPPOSITE[src.side] if src.inner else src.side
        if (_is_h(a0, b0) or _is_v(a0, b0)) and _dir_of(a0, b0) != src_want:
            out.append(Issue("DGM-ARROW", "error",
                             f"cạnh {e.id}: rời cổng {src.id} ({src.side}) nhưng đoạn đầu hướng {_dir_of(a0, b0)}"))
        if e.dir == "both":
            tail0 = abs(a0[0] - b0[0]) + abs(a0[1] - b0[1])
            if tail0 < st["min_tail"] - EPS:
                out.append(Issue("DGM-ARROW", "error", f"cạnh {e.id}: đoạn đầu {tail0:.1f} < {st['min_tail']} (mũi tên hai chiều)"))
    return out


def check_cross_node(spec: Spec) -> list[Issue]:
    out = []
    ports = spec.ports()
    for e in spec.edges:
        ends = {ports[e.src].node, ports[e.dst].node}
        anc = set()
        for pid in (e.src, e.dst):
            anc.update(spec.port_ancestors(ports[pid]))
        for a, b in _segments(e):
            for n in spec.nodes.values():
                if n.id in ends:
                    continue
                if _seg_hits_rect(a, b, n.rect):
                    out.append(Issue("DGM-CROSS-NODE", "error", f"cạnh {e.id} xuyên qua nút '{n.id}' ({a}→{b})"))
            for g in spec.groups.values():
                if g.id in anc:
                    continue
                if _seg_hits_rect(a, b, g.rect):
                    out.append(Issue("DGM-CROSS-NODE", "error", f"cạnh {e.id} chạy xuyên nhóm '{g.id}' ({a}→{b})"))
    return out


def _overlap_1d(a0, a1, b0, b1) -> float:
    lo, hi = max(min(a0, a1), min(b0, b1)), min(max(a0, a1), max(b0, b1))
    return hi - lo


def check_overlap(spec: Spec) -> list[Issue]:
    """Hai đoạn song song của hai cạnh khác net không được chồng hoặc sát hơn edge_sep."""
    sep = load_style()["spacing"]["edge_sep"]
    out = []
    es = spec.edges
    for i in range(len(es)):
        for j in range(i + 1, len(es)):
            ei, ej = es[i], es[j]
            if ei.net and ei.net == ej.net:
                continue
            for a, b in _segments(ei):
                for c, d in _segments(ej):
                    if _is_h(a, b) and _is_h(c, d):
                        if abs(a[1] - c[1]) < sep - 0.01 and _overlap_1d(a[0], b[0], c[0], d[0]) > 0.5:
                            out.append(Issue("DGM-OVERLAP", "error",
                                             f"cạnh {ei.id} và {ej.id} chồng/sát nhau (ngang, y={a[1]:.1f} và {c[1]:.1f})"))
                    elif _is_v(a, b) and _is_v(c, d):
                        if abs(a[0] - c[0]) < sep - 0.01 and _overlap_1d(a[1], b[1], c[1], d[1]) > 0.5:
                            out.append(Issue("DGM-OVERLAP", "error",
                                             f"cạnh {ei.id} và {ej.id} chồng/sát nhau (dọc, x={a[0]:.1f} và {c[0]:.1f})"))
    return out


def crossings(spec: Spec) -> int:
    n = 0
    es = spec.edges
    for i in range(len(es)):
        for j in range(i + 1, len(es)):
            if es[i].net and es[i].net == es[j].net:
                continue
            for a, b in _segments(es[i]):
                for c, d in _segments(es[j]):
                    if _is_h(a, b) and _is_v(c, d):
                        h, v = (a, b), (c, d)
                    elif _is_v(a, b) and _is_h(c, d):
                        h, v = (c, d), (a, b)
                    else:
                        continue
                    x, y = v[0][0], h[0][1]
                    if min(h[0][0], h[1][0]) + 0.5 < x < max(h[0][0], h[1][0]) - 0.5 and \
                       min(v[0][1], v[1][1]) + 0.5 < y < max(v[0][1], v[1][1]) - 0.5:
                        n += 1
    return n


def check_crossings(spec: Spec) -> list[Issue]:
    limit = spec.meta.get("max_crossings", load_style()["limits"]["max_crossings"])
    n = crossings(spec)
    if n > limit:
        return [Issue("DGM-CROSS", "warn", f"{n} điểm giao cắt giữa các cạnh (ngưỡng {limit}); tách hình hoặc đổi thứ tự cổng")]
    return []


def check_jogs(spec: Spec) -> list[Issue]:
    """Đoạn gấp khúc ngắn (bậc thang vài px) trông cẩu thả: cạnh có đoạn giữa ngắn hơn min_jog."""
    out = []
    for e in spec.edges:
        for k in range(1, len(e.points) - 2):
            a, b = e.points[k], e.points[k + 1]
            ln = abs(a[0] - b[0]) + abs(a[1] - b[1])
            if 0.75 < ln < 10:   # dưới 0,75 px là sai số làm tròn lưới, không nhìn thấy
                out.append(Issue("DGM-JOG", "error", f"cạnh {e.id}: đoạn gấp khúc ngắn {ln:.1f} px tại {a}"))
    return out


def check_ports(spec: Spec) -> list[Issue]:
    sp = load_style()["spacing"]
    out = []
    for n in spec.nodes.values():
        for side in ("west", "east", "north", "south"):
            ps = sorted((p for p in n.ports if p.side == side), key=lambda p: (p.y if side in ("west", "east") else p.x))
            for p in ps:
                on_edge = {"west": abs(p.x - n.rect.x), "east": abs(p.x - n.rect.right),
                           "north": abs(p.y - n.rect.y), "south": abs(p.y - n.rect.bottom)}[side]
                if on_edge > EPS:
                    out.append(Issue("DGM-PORT", "error", f"cổng {p.id} không nằm trên cạnh {side} của nút"))
                coord = p.y if side in ("west", "east") else p.x
                lo, hi = (n.rect.y, n.rect.bottom) if side in ("west", "east") else (n.rect.x, n.rect.right)
                margin = sp["port_margin"] if side in ("west", "east") else n.ns_pitch / 2
                if coord < lo + margin - EPS or coord > hi - margin + EPS:
                    out.append(Issue("DGM-PORT", "error", f"cổng {p.id} cách góc nút < {margin:.0f}"))
                if side in ("west", "east") and not p.auto and not n.ew_free and coord < n.rect.y + n.header_h - EPS:
                    out.append(Issue("DGM-PORT", "error", f"cổng {p.id} nằm trên vùng chữ của nút"))
            for a, b in zip(ps, ps[1:]):
                d = abs((b.y - a.y) if side in ("west", "east") else (b.x - a.x))
                need = sp["port_pitch"] if side in ("west", "east") else n.ns_pitch
                if d < need - EPS:
                    out.append(Issue("DGM-PORT", "error", f"cổng {a.id} và {b.id} cách nhau {d:.1f} < {need:.0f}"))
    return out


def check_pins(spec: Spec) -> list[Issue]:
    """Chân ngoài của nhóm: nằm trên viền, cách nhau đủ xa, nhãn phía ngoài không đè nút, nhóm khác, nhãn khác hay cạnh."""
    sp = load_style()["spacing"]
    out = []
    labels = []
    for g in spec.groups.values():
        for side in ("west", "east", "north", "south"):
            ps = sorted((p for p in g.pins if p.side == side), key=lambda p: p.y if side in ("west", "east") else p.x)
            for p in ps:
                border = {"west": g.rect.x, "east": g.rect.right, "north": g.rect.y, "south": g.rect.bottom}[side]
                off = abs((p.x if side in ("west", "east") else p.y) - border)
                if off > EPS:
                    out.append(Issue("DGM-PIN", "error", f"chân {p.id} không nằm trên viền {side} của nhóm"))
                coord = p.y if side in ("west", "east") else p.x
                lo, hi = (g.rect.y, g.rect.bottom) if side in ("west", "east") else (g.rect.x, g.rect.right)
                if coord < lo + 12 - EPS or coord > hi - 12 + EPS:
                    out.append(Issue("DGM-PIN", "error", f"chân {p.id} cách góc nhóm < 12"))
            for a, b in zip(ps, ps[1:]):
                d = abs((b.y - a.y) if side in ("west", "east") else (b.x - a.x))
                need = max(sp["port_pitch"], max(a.label_w, b.label_w) + 8) if side in ("north", "south") else sp["port_pitch"]
                if d < need - EPS:
                    out.append(Issue("DGM-PIN", "error", f"chân {a.id} và {b.id} cách nhau {d:.1f} < {need:.0f}"))
        for p in g.pins:
            labels.append(p)
    for p in labels:
        r = p.label_rect
        for n in spec.nodes.values():
            if r.overlaps(n.rect):
                out.append(Issue("DGM-PIN", "error", f"nhãn chân {p.id} đè nút '{n.id}'"))
        for g2 in spec.groups.values():
            if g2.id != p.node and r.overlaps(g2.rect) and not g2.rect.contains(r):
                out.append(Issue("DGM-PIN", "error", f"nhãn chân {p.id} đè nhóm '{g2.id}'"))
            if g2.id == p.node and r.overlaps(g2.rect):
                out.append(Issue("DGM-PIN", "error", f"nhãn chân {p.id} nằm trong khung nhóm (phải ở phía ngoài)"))
        for e in spec.edges:
            for a, b in _segments(e):
                if _seg_hits_rect(a, b, r, shrink=0.0):
                    out.append(Issue("DGM-PIN", "error", f"nhãn chân {p.id} đè cạnh {e.id}"))
    for i in range(len(labels)):
        for j in range(i + 1, len(labels)):
            if labels[i].label_rect.overlaps(labels[j].label_rect):
                out.append(Issue("DGM-PIN", "error", f"nhãn chân {labels[i].id} và {labels[j].id} chồng nhau"))
    return out


def check_fit(spec: Spec) -> list[Issue]:
    """Chữ không tràn khung: so kích thước nút thực với chữ đo lại."""
    st = load_style()
    sz, sp = st["sizes"], st["spacing"]
    out = []
    for n in spec.nodes.values():
        kind = "mono" if n.mono else "sans"
        need_w = max([text_width(ln, sz["node"], "bold") for ln in n.label_lines] +
                     [text_width(ln, sz["sub"], kind) for ln in n.sub_lines] + [0]) + 2 * sp["pad"]
        if n.rect.w + 0.01 < need_w:
            out.append(Issue("DGM-FIT", "error", f"nút '{n.id}': chữ rộng {need_w:.1f} > khung {n.rect.w:.1f}"))
        if n.rect.h + 0.01 < n.header_h + n.bottom_extra:
            out.append(Issue("DGM-FIT", "error", f"nút '{n.id}': chữ cao {n.header_h:.1f} > khung {n.rect.h:.1f}"))
        west = max((p.label_w for p in n.ports if p.side == "west"), default=0)
        east = max((p.label_w for p in n.ports if p.side == "east"), default=0)
        if west + east + (12 if west and east else 0) + 2 * sp["pad"] > n.rect.w + 0.01:
            out.append(Issue("DGM-FIT", "error", f"nút '{n.id}': nhãn cổng hai bên đè nhau"))
    for g in spec.groups.values():
        if g.label_w + 2 * sp["group_pad"] > g.rect.w + 0.01:
            out.append(Issue("DGM-FIT", "error", f"nhóm '{g.id}': tiêu đề rộng hơn khung"))
    return out


def check_space(spec: Spec) -> list[Issue]:
    sp = load_style()["spacing"]
    out = []
    ns = list(spec.nodes.values())
    for i in range(len(ns)):
        for j in range(i + 1, len(ns)):
            if ns[i].rect.inflate(sp["min_node_gap"] / 2 - 0.01).overlaps(ns[j].rect.inflate(sp["min_node_gap"] / 2 - 0.01)):
                out.append(Issue("DGM-SPACE", "error", f"nút '{ns[i].id}' và '{ns[j].id}' cách nhau < {sp['min_node_gap']}"))
    for n in ns:
        if n.group is None:
            continue
        g = spec.groups[n.group]
        pad = sp["group_pad"]
        if not g.rect.contains(n.rect.inflate(pad - 0.5)) and not (
                g.rect.contains(n.rect) and n.rect.y - g.rect.y >= sp["group_pad_top"] - 0.5 and
                n.rect.x - g.rect.x >= pad - 0.5 and g.rect.right - n.rect.right >= pad - 0.5 and
                g.rect.bottom - n.rect.bottom >= pad - 0.5):
            out.append(Issue("DGM-SPACE", "error", f"nút '{n.id}' sát viền nhóm '{g.id}' (< {pad})"))
    return out


def check_labels(spec: Spec) -> list[Issue]:
    out = []
    labeled = [e for e in spec.edges if e.label]
    for e in labeled:
        r = e.label_rect
        if r is None:
            out.append(Issue("DGM-LABEL", "error", f"cạnh {e.id}: chưa đặt được nhãn '{e.label}'"))
            continue
        for n in spec.nodes.values():
            if r.overlaps(n.rect):
                out.append(Issue("DGM-LABEL", "error", f"nhãn '{e.label}' của cạnh {e.id} đè nút '{n.id}'"))
        for o in spec.edges:
            if o is e:
                continue
            for a, b in _segments(o):
                if _seg_hits_rect(a, b, r, shrink=0.0):
                    out.append(Issue("DGM-LABEL", "error", f"nhãn '{e.label}' của cạnh {e.id} đè cạnh {o.id}"))
        near = min((abs(((a[0] + b[0]) / 2) - (r.x + r.w / 2)) + abs(((a[1] + b[1]) / 2) - (r.y + r.h / 2))
                    if False else _dist_rect_seg(r, a, b)) for a, b in _segments(e))
        if near > 16:
            out.append(Issue("DGM-LABEL", "error", f"nhãn '{e.label}' cách cạnh {e.id} {near:.0f} px (> 14)"))
    for i in range(len(labeled)):
        for j in range(i + 1, len(labeled)):
            a, b = labeled[i].label_rect, labeled[j].label_rect
            if a and b and a.overlaps(b):
                out.append(Issue("DGM-LABEL", "error", f"nhãn của cạnh {labeled[i].id} và {labeled[j].id} chồng nhau"))
    return out


def _dist_rect_seg(r: Rect, a, b) -> float:
    x0, x1 = sorted((a[0], b[0]))
    y0, y1 = sorted((a[1], b[1]))
    dx = max(r.x - x1, x0 - r.right, 0)
    dy = max(r.y - y1, y0 - r.bottom, 0)
    return (dx * dx + dy * dy) ** 0.5


def check_canvas(geo: Geometry) -> list[Issue]:
    st = load_style()
    page = geo.spec.meta["fit"]["page"]
    fit = st["fit"][page]
    scale = min(1.0, fit["width_pt"] / geo.width)
    out = []
    sizes = st["sizes"]
    smallest = min(sizes["sub"], sizes["port"], sizes["edge"], sizes["legend"], sizes["node"], sizes["group"])
    eff = smallest * scale
    if eff < st["min_effective_pt"] - 0.01:
        out.append(Issue("DGM-FONT", "error",
                         f"hình rộng {geo.width:.0f} > {fit['width_pt']:.0f} (trang {page}): cỡ chữ nhỏ nhất còn {eff:.1f} pt < {st['min_effective_pt']}; tách hình"))
    if geo.height * scale > fit["max_height_pt"]:
        out.append(Issue("DGM-CANVAS", "error",
                         f"hình cao {geo.height * scale:.0f} pt > {fit['max_height_pt']} pt (trang {page}); tách hình"))
    return out


def validate(geo: Geometry) -> list[Issue]:
    spec = geo.spec
    issues: list[Issue] = []
    for chk in (check_orthogonal, check_arrows, check_cross_node, check_overlap, check_crossings, check_jogs,
                check_ports, check_pins, check_fit, check_space, check_labels):
        issues += chk(spec)
    issues += check_canvas(geo)
    return issues


def errors(issues: list[Issue]) -> list[Issue]:
    return [i for i in issues if i.severity == "error"]
