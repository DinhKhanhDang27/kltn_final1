"""Bố trí và định tuyến bằng ELK (elkjs qua Node) rồi chuẩn hóa hình học (D82)."""
from __future__ import annotations

import json
import shutil
import subprocess
from dataclasses import dataclass, field
from pathlib import Path

from metrics import line_height, load_style, size_spec, text_width
from model import Rect, Spec

HERE = Path(__file__).resolve().parent
NODE_DIR = HERE / "node"
SIDE = {"west": "WEST", "east": "EAST", "north": "NORTH", "south": "SOUTH"}

# Các lần thử: khoảng cách lớn dần (và đổi chiến lược đặt nút) khi bộ kiểm phát hiện vi phạm.
ATTEMPTS = [
    {"layer": 48, "node": 24, "edge": 10, "place": "BRANDES_KOEPF"},
    {"layer": 56, "node": 32, "edge": 12, "place": "BRANDES_KOEPF"},
    {"layer": 72, "node": 36, "edge": 16, "place": "NETWORK_SIMPLEX"},
    {"layer": 88, "node": 40, "edge": 20, "place": "BRANDES_KOEPF"},
    {"layer": 104, "node": 48, "edge": 24, "place": "NETWORK_SIMPLEX"},
]


class LayoutError(Exception):
    pass


@dataclass
class LegendItem:
    kind: str          # "node" | "edge"
    cls: str
    x: float
    y: float
    text: str
    text_x: float
    w: float           # bề rộng cả mục (swatch + chữ)


@dataclass
class Geometry:
    spec: Spec
    width: float = 0.0
    height: float = 0.0
    legend: list[LegendItem] = field(default_factory=list)
    attempt: int = 0


def find_node() -> str:
    exe = shutil.which("node")
    if not exe:
        raise LayoutError("không tìm thấy 'node' (cần Node 22, xem util/diagram/setup.sh)")
    if not (NODE_DIR / "node_modules" / "elkjs").is_dir():
        raise LayoutError("chưa cài elkjs: chạy util/diagram/setup.sh")
    return exe


def _graph(spec: Spec, p: dict) -> dict:
    st = load_style()
    sp, sz = st["spacing"], st["sizes"]
    # Nhãn cạnh do bộ đặt nhãn riêng xử lý (nhãn làm nút giả của ELK gây đoạn gấp 1 px): chừa chỗ trong khoảng cách giữa các lớp
    label_gap = max((e.label_w for e in spec.edges if e.label), default=0) + 28
    if spec.meta["direction"] == "right":
        p = {**p, "layer": max(p["layer"], label_gap)}
    else:
        p = {**p, "layer": max(28, p["layer"] - 24)}       # chiều dọc: khoảng cách lớp nhỏ hơn để hình thấp
    root_opts = {
        "elk.algorithm": "layered",
        "elk.direction": "RIGHT" if spec.meta["direction"] == "right" else "DOWN",
        "elk.edgeRouting": "ORTHOGONAL",
        "elk.hierarchyHandling": "INCLUDE_CHILDREN",
        "elk.json.edgeCoords": "ROOT",
        "elk.json.shapeCoords": "ROOT",
        "elk.randomSeed": "1",
        "elk.spacing.nodeNode": str(p["node"]),
        "elk.layered.spacing.nodeNodeBetweenLayers": str(p["layer"]),
        "elk.spacing.edgeEdge": str(p["edge"]),
        "elk.layered.spacing.edgeEdgeBetweenLayers": str(p["edge"]),
        "elk.spacing.edgeNode": str(max(16, p["edge"])),
        "elk.layered.spacing.edgeNodeBetweenLayers": str(max(16, p["edge"])),
        "elk.spacing.portPort": str(sp["port_pitch"]),
        "elk.spacing.labelNode": "6",
        "elk.layered.nodePlacement.strategy": p["place"],
        "elk.layered.crossingMinimization.strategy": "LAYER_SWEEP",
        "elk.layered.considerModelOrder.strategy": "NODES_AND_EDGES",
        "elk.layered.nodePlacement.favorStraightEdges": "true",
    }
    # ELK không kế thừa các tùy chọn khoảng cách xuống nhóm: lặp lại chúng ở từng nhóm (mô hình thứ tự không hỗ trợ lồng nhau)
    inherited = {k: v for k, v in root_opts.items()
                 if k.startswith(("elk.spacing.", "elk.layered.spacing.", "elk.layered.nodePlacement."))}
    root_opts["elk.padding"] = (f"[top={sp['canvas_margin']},left={sp['canvas_margin']},"
                                f"bottom={sp['canvas_margin']},right={sp['canvas_margin']}]")

    def node_json(n):
        explicit = any(not q.auto for q in n.ports)
        opts = {}
        ports = []
        if not n.ports:
            pass
        elif explicit:
            # Có cổng khai báo: đặt cổng cố định theo thứ tự khai báo (rồi tới cổng tự động), cách đều port_pitch,
            # bắt đầu dưới phần chữ của nút, để nhãn cổng không đè chữ và cạnh thẳng hàng dễ hơn.
            opts["elk.portConstraints"] = "FIXED_POS"
            for side in ("west", "east", "north", "south"):
                ordered = [q for q in n.ports if q.side == side and not q.auto] + \
                          [q for q in n.ports if q.side == side and q.auto]
                for i, q in enumerate(ordered):
                    if side in ("west", "east"):
                        qx = 0 if side == "west" else n.w
                        qy = (n.h / 2 + (i - (len(ordered) - 1) / 2) * sp["port_pitch"]) if n.ew_free \
                            else n.header_h + sp["port_margin"] + i * sp["port_pitch"]
                        if q.id in n.port_pos:
                            qy = n.port_pos[q.id]
                    else:
                        start = (n.w - (len(ordered) - 1) * n.ns_pitch) / 2
                        qx, qy = start + i * n.ns_pitch, (0 if side == "north" else n.h)
                        if q.id in n.port_pos:
                            qx = n.port_pos[q.id]
                    ports.append({"id": q.id, "x": qx, "y": qy, "width": 0, "height": 0,
                                  "layoutOptions": {"elk.port.side": SIDE[side]}})
        else:
            opts["elk.portConstraints"] = "FIXED_SIDE"
            opts["elk.spacing.portsSurrounding"] = (
                f"[top={(sp['port_margin'] if n.ew_free else n.header_h + 6)},left=0,bottom={sp['port_margin']},right={sp['port_margin']}]")
            ports = [{"id": q.id, "width": 0, "height": 0, "layoutOptions": {"elk.port.side": SIDE[q.side]}}
                     for q in n.ports]
        return {"id": "n:" + n.id, "width": n.w, "height": n.h, "layoutOptions": opts, "ports": ports}

    children_of: dict[str | None, list] = {None: []}
    for g in spec.groups.values():
        children_of.setdefault(g.parent, [])
    for g in spec.groups.values():
        minw = g.label_w + 2 * sp["group_pad"]
        gj = {"id": "g:" + g.id, "children": [],
              "ports": [{"id": q.id, "width": 0, "height": 0, "layoutOptions": {"elk.port.side": SIDE[q.side]}}
                        for q in g.pins],
              "layoutOptions": {
                  **inherited,
                  
                  "elk.padding": f"[top={sp['group_pad_top']},left={sp['group_pad']},bottom={sp['group_pad']},right={sp['group_pad']}]",
                  "elk.nodeSize.constraints": "MINIMUM_SIZE",
                  "elk.nodeSize.minimum": f"({minw:.0f},{sp['group_pad_top'] + sp['group_pad']})"}}
        children_of.setdefault(g.parent, []).append(("g", g.id, gj))
    for n in spec.nodes.values():
        children_of.setdefault(n.group, []).append(("n", n.id, node_json(n)))

    def build(parent):
        out = []
        for kind, ident, js in children_of.get(parent, []):
            if kind == "g":
                js["children"] = build(ident)
            out.append(js)
        return out

    edges = []
    for e in spec.edges:
        ej = {"id": e.id, "sources": [e.src], "targets": [e.dst]}
        edges.append(ej)
    return {"id": "root", "layoutOptions": root_opts, "children": build(None), "edges": edges}


def _clean(points: list[tuple[float, float]]) -> list[tuple[float, float]]:
    pts = [(round(x, 2), round(y, 2)) for x, y in points]
    out: list[tuple[float, float]] = []
    for p in pts:
        if out and abs(out[-1][0] - p[0]) < 0.01 and abs(out[-1][1] - p[1]) < 0.01:
            continue
        out.append(p)
    changed = True
    while changed and len(out) > 2:                       # bỏ điểm giữa nằm thẳng hàng
        changed = False
        for i in range(1, len(out) - 1):
            a, b, c = out[i - 1], out[i], out[i + 1]
            if (abs(a[0] - b[0]) < 0.01 and abs(b[0] - c[0]) < 0.01) or (abs(a[1] - b[1]) < 0.01 and abs(b[1] - c[1]) < 0.01):
                del out[i]
                changed = True
                break
    return out


def _seg_rect_hit(a, b, r: Rect) -> bool:
    x0, x1 = sorted((a[0], b[0]))
    y0, y1 = sorted((a[1], b[1]))
    return x1 > r.x and x0 < r.right and y1 > r.y and y0 < r.bottom


def place_labels(spec: Spec) -> None:
    """Đặt nhãn cạnh lên đoạn thẳng đủ dài (trên/dưới đoạn ngang, bên phải/trái đoạn dọc), tránh nút, cạnh khác và nhãn đã đặt."""
    placed: list[Rect] = []
    nodes = [n.rect for n in spec.nodes.values()]
    ecls = load_style()["edge_classes"]
    for e in sorted((x for x in spec.edges if x.label), key=lambda x: len(x.label), reverse=True):
        w, h = e.label_w, e.label_h
        off = ecls[e.cls]["width"] / 2 + 1.5                  # nhãn cách nét vẽ, không đè lên nét dày
        cands: list[Rect] = []
        segs = sorted(zip(e.points[:-1], e.points[1:]), key=lambda ab: -(abs(ab[0][0] - ab[1][0]) + abs(ab[0][1] - ab[1][1])))
        for a, b in segs:
            ln = abs(a[0] - b[0]) + abs(a[1] - b[1])
            if abs(a[1] - b[1]) < 0.01 and ln >= w + 8:           # đoạn ngang: thử nhiều vị trí dọc theo đoạn
                lo, hi = min(a[0], b[0]) + w / 2 + 4, max(a[0], b[0]) - w / 2 - 4
                for fr in (0.5, 0.35, 0.65, 0.2, 0.8, 0.05, 0.95):
                    cx = min(max(min(a[0], b[0]) + ln * fr, lo), hi)
                    cands.append(Rect(cx - w / 2, a[1] - h - off, w, h))
                    cands.append(Rect(cx - w / 2, a[1] + off, w, h))
            elif abs(a[0] - b[0]) < 0.01 and ln >= h + 8:         # đoạn dọc
                lo, hi = min(a[1], b[1]) + h / 2 + 4, max(a[1], b[1]) - h / 2 - 4
                for fr in (0.5, 0.35, 0.65, 0.2, 0.8, 0.05, 0.95):
                    cy = min(max(min(a[1], b[1]) + ln * fr, lo), hi)
                    cands.append(Rect(a[0] + off + 1, cy - h / 2, w, h))
                    cands.append(Rect(a[0] - off - 1 - w, cy - h / 2, w, h))
        best, best_bad = None, 10 ** 9
        for r in cands:
            bad = sum(r.overlaps(n) for n in nodes) + sum(r.overlaps(q) for q in placed)
            bad += sum(_seg_rect_hit(a, b, r) for o in spec.edges if o is not e for a, b in zip(o.points[:-1], o.points[1:]))
            if bad < best_bad:
                best, best_bad = r, bad
                if bad == 0:
                    break
        e.label_rect = best
        if best is not None:
            placed.append(best)


def _legend(geo: Geometry, content_w: float) -> float:
    """Sắp chú giải thành các hàng; trả về chiều cao dùng."""
    st = load_style()
    sz, sp = st["sizes"], st["spacing"]
    spec = geo.spec
    used_nodes = sorted({n.cls for n in spec.nodes.values()} | {g.cls for g in spec.groups.values()},
                        key=list(st["node_classes"]).index)
    used_edges = sorted({e.cls for e in spec.edges}, key=list(st["edge_classes"]).index)
    items = [("node", c, st["node_classes"][c]["legend"]) for c in used_nodes] + \
            [("edge", c, st["edge_classes"][c]["legend"]) for c in used_edges]
    if not items:
        return 0.0
    x0 = sp["canvas_margin"]
    maxw = max(content_w, 360.0)
    row_h = max(line_height(sz["legend"]), 14) + 4
    x, row = x0, 0
    for kind, cls, text in items:
        sw = 26 if kind == "edge" else 18
        w = sw + 6 + text_width(text, sz["legend"]) + 16
        if x > x0 and x + w - 16 > x0 + maxw:
            x, row = x0, row + 1
        geo.legend.append(LegendItem(kind, cls, x, row * row_h, text, x + sw + 6, w))
        x += w
    return (row + 1) * row_h


def run_elk(spec: Spec, p: dict) -> dict:
    node = find_node()
    payload = json.dumps(_graph(spec, p), ensure_ascii=False)
    r = subprocess.run([node, str(NODE_DIR / "elk_layout.mjs")], input=payload, capture_output=True, text=True,
                       cwd=NODE_DIR, timeout=120)
    if r.returncode != 0:
        raise LayoutError("ELK lỗi: " + r.stderr.strip()[:400])
    return json.loads(r.stdout)


def _peer_pos(spec: Spec, n, p) -> float | None:
    """Tọa độ (dọc trục của cạnh chứa cổng) của đầu kia của cạnh nối vào cổng p."""
    ports = spec.ports()
    for e in spec.edges:
        for mine, other in ((e.src, e.dst), (e.dst, e.src)):
            if mine == p.id:
                q = ports[other]
                return q.x if p.side in ("north", "south") else q.y
    return None


def _align_bars(spec: Spec) -> bool:
    """Nút dạng thanh (bar): đặt cổng theo vị trí đối tác, kéo dài nút cho vừa; trả về True nếu có thay đổi."""
    sp = load_style()["spacing"]
    changed = False
    for n in spec.nodes.values():
        if not n.bar:
            continue
        if not hasattr(n, "base_wh"):
            n.base_wh = (n.w, n.h)
        axis_x = any(p.side in ("north", "south") for p in n.ports)
        wants = []
        for p in n.ports:
            v = _peer_pos(spec, n, p)
            if v is not None:
                wants.append((v, p))
        if not wants:
            continue
        wants.sort(key=lambda t: (t[0], t[1].id))
        pitch = n.ns_pitch if axis_x else sp["port_pitch"]
        margin = max(pitch / 2, sp["port_margin"])
        # mỗi phía của thanh tính riêng (thang tọa độ riêng), thanh dài theo phía dài nhất, phía ngắn hơn căn giữa
        per_side: dict[str, list] = {}
        for v, p in wants:
            per_side.setdefault(p.side, []).append((v, p))
        spans = {}
        local: dict[str, float] = {}
        for side, items in per_side.items():
            last = None
            first_v = items[0][0]
            for v, p in items:
                x = v - first_v
                if last is not None and x - last < pitch:
                    x = last + pitch
                local[p.id] = x
                last = x
            spans[side] = last
        full = max(spans.values())
        if axis_x:
            width = max(n.base_wh[0], full + 2 * margin)
            width = -(-width // sp["grid"]) * sp["grid"]
            start = (width - full) / 2
            new = (width, n.h)
        else:
            top0 = 0 if n.ew_free else n.header_h
            height = max(n.base_wh[1], top0 + sp["port_margin"] + full + sp["port_margin"] + 8)
            height = -(-height // sp["grid"]) * sp["grid"]
            start = top0 + sp["port_margin"] + (height - top0 - 2 * sp["port_margin"] - full) / 2
            new = (n.w, height)
        rel = {}
        for side, items in per_side.items():
            off = start + (full - spans[side]) / 2
            for v, p in items:
                rel[p.id] = off + local[p.id]
        rel = {k: round(v, 2) for k, v in rel.items()}
        if rel != n.port_pos or abs(new[0] - n.w) > 0.5 or abs(new[1] - n.h) > 0.5:
            changed = True
        n.port_pos, n.w, n.h = rel, new[0], new[1]
    return changed


def layout(spec: Spec, attempt: int = 0) -> Geometry:
    """Bố trí với bộ tham số ATTEMPTS[attempt]; nút thanh được căn lại với đối tác (tối đa 3 vòng); trả về Geometry."""
    size_spec(spec)
    for n in spec.nodes.values():
        n.port_pos = {}
    geo = _run(spec, attempt)
    for _ in range(5):
        if not _align_bars(spec):
            break
        geo = _run(spec, attempt)
    return geo


def _pin_label_rect(q, h: float) -> Rect:
    w = q.label_w + 6
    if q.side == "north":
        return Rect(q.x - w / 2, q.y - 5 - h, w, h)
    if q.side == "south":
        return Rect(q.x - w / 2, q.y + 5, w, h)
    if q.side == "west":
        return Rect(q.x - 6 - w, q.y - h / 2, w, h)
    return Rect(q.x + 6, q.y - h / 2, w, h)


def _run(spec: Spec, attempt: int) -> Geometry:
    st = load_style()
    sp = st["spacing"]
    res = run_elk(spec, ATTEMPTS[min(attempt, len(ATTEMPTS) - 1)])
    ports = spec.ports()
    pos: dict[str, dict] = {}

    def walk(js):
        for c in js.get("children", []):
            pos[c["id"]] = c
            walk(c)
    walk(res)
    for n in spec.nodes.values():
        c = pos["n:" + n.id]
        n.rect = Rect(c["x"], c["y"], c["width"], c["height"])
        for q in c.get("ports", []):
            ports[q["id"]].x, ports[q["id"]].y = q["x"], q["y"]
    pin_h = line_height(st["sizes"]["port"]) + 2
    for g in spec.groups.values():
        c = pos["g:" + g.id]
        g.rect = Rect(c["x"], c["y"], c["width"], c["height"])
        for q in c.get("ports", []):
            ports[q["id"]].x, ports[q["id"]].y = q["x"], q["y"]
    for g in spec.groups.values():
        for q in g.pins:
            q.label_rect = _pin_label_rect(q, pin_h)
    for ej, e in zip(res.get("edges", []), spec.edges):
        sec = ej["sections"][0]
        pts = [(sec["startPoint"]["x"], sec["startPoint"]["y"])] + \
              [(b["x"], b["y"]) for b in sec.get("bendPoints", [])] + \
              [(sec["endPoint"]["x"], sec["endPoint"]["y"])]
        e.points = _clean(pts)
    place_labels(spec)
    geo = Geometry(spec, attempt=attempt)
    # khung vẽ: bao mọi thứ rồi tịnh tiến để lề = canvas_margin
    xs, ys, xe, ye = [], [], [], []
    pin_rects = [q.label_rect for g in spec.groups.values() for q in g.pins]
    for r in [n.rect for n in spec.nodes.values()] + [g.rect for g in spec.groups.values()] + \
             [e.label_rect for e in spec.edges if e.label_rect] + pin_rects:
        xs.append(r.x); ys.append(r.y); xe.append(r.right); ye.append(r.bottom)
    for e in spec.edges:
        for x, y in e.points:
            xs.append(x); ys.append(y); xe.append(x); ye.append(y)
    dx, dy = sp["canvas_margin"] - min(xs), sp["canvas_margin"] - min(ys)
    for n in spec.nodes.values():
        n.rect.x += dx; n.rect.y += dy
    for g in spec.groups.values():
        g.rect.x += dx; g.rect.y += dy
    for q in ports.values():
        q.x += dx; q.y += dy
    for r in pin_rects:
        r.x += dx; r.y += dy
    for e in spec.edges:
        e.points = [(round(x + dx, 2), round(y + dy, 2)) for x, y in e.points]
        if e.label_rect:
            e.label_rect.x += dx; e.label_rect.y += dy
    content_w = max(xe) - min(xs)
    content_h = max(ye) - min(ys)
    legend_h = _legend(geo, content_w) if spec.meta["legend"] else 0.0
    top = content_h + 2 * sp["canvas_margin"] + (sp["legend_gap"] if legend_h else 0)
    for it in geo.legend:
        it.y += top - sp["canvas_margin"] * 0 - 0.0
    geo.width = round(max(content_w, max((it.x + it.w - 16 for it in geo.legend), default=0) - sp["canvas_margin"])
                      + 2 * sp["canvas_margin"], 2)
    geo.height = round(content_h + 2 * sp["canvas_margin"] + (sp["legend_gap"] + legend_h if legend_h else 0), 2)
    return geo
