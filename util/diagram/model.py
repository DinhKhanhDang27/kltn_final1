"""Mô hình dữ liệu của bộ vẽ sơ đồ (D82): nạp .dgm.yml, kiểm schema và tham chiếu, tạo cổng tự động."""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path

import jsonschema
import yaml

HERE = Path(__file__).resolve().parent
SCHEMA = json.loads((HERE / "schema.json").read_text(encoding="utf-8"))
SIDES = ("west", "east", "north", "south")


class SpecError(Exception):
    """Lỗi trong file mô tả (schema, tham chiếu); danh sách thông điệp ở .errors."""

    def __init__(self, errors: list[str]):
        super().__init__("; ".join(errors))
        self.errors = errors


@dataclass
class Rect:
    x: float
    y: float
    w: float
    h: float

    @property
    def right(self) -> float:
        return self.x + self.w

    @property
    def bottom(self) -> float:
        return self.y + self.h

    def inflate(self, d: float) -> "Rect":
        return Rect(self.x - d, self.y - d, self.w + 2 * d, self.h + 2 * d)

    def overlaps(self, o: "Rect", eps: float = 0.01) -> bool:
        return self.x < o.right - eps and o.x < self.right - eps and self.y < o.bottom - eps and o.y < self.bottom - eps

    def contains(self, o: "Rect", eps: float = 0.01) -> bool:
        return o.x >= self.x - eps and o.y >= self.y - eps and o.right <= self.right + eps and o.bottom <= self.bottom + eps


@dataclass
class Port:
    id: str            # id đầy đủ "nút.cổng"
    node: str
    side: str
    label: str = ""
    auto: bool = False
    inner: bool = False   # cổng trên biên nhóm: cạnh nối với phần tử bên trong đi theo hướng ngược lại với cổng của nút
    x: float = 0.0     # tọa độ tuyệt đối sau khi bố trí
    y: float = 0.0
    label_w: float = 0.0
    label_rect: "Rect | None" = None   # nhãn chân ngoài của nhóm (vẽ phía ngoài khung)


@dataclass
class Node:
    id: str
    label: str
    sub: list[str]
    cls: str
    group: str | None
    mono: bool
    bar: bool
    fixed_w: float | None
    fixed_h: float | None
    ports: list[Port] = field(default_factory=list)
    # điền bởi metrics.size_node
    label_lines: list[str] = field(default_factory=list)
    sub_lines: list[str] = field(default_factory=list)
    text_w: float = 0.0
    header_h: float = 0.0
    top_extra: float = 0.0      # dải trên dành cho nhãn cổng phía bắc
    bottom_extra: float = 0.0   # dải dưới dành cho nhãn cổng phía nam
    ns_pitch: float = 16.0      # khoảng cách cổng bắc/nam (>= bề rộng nhãn + đệm)
    w: float = 0.0
    h: float = 0.0
    rect: Rect | None = None
    port_pos: dict = field(default_factory=dict)
    ew_free: bool = False   # cổng tây/đông không nhãn: đặt giữa cạnh, không cần dải riêng dưới vùng chữ   # nút dạng thanh: vị trí cổng (tương đối) đã căn với đối tác


@dataclass
class Group:
    id: str
    label: str
    cls: str
    parent: str | None
    label_w: float = 0.0
    rect: Rect | None = None
    pins: list = field(default_factory=list)


@dataclass
class Edge:
    id: str
    src: str           # id cổng đầy đủ
    dst: str
    label: str
    cls: str
    dir: str
    net: str
    points: list[tuple[float, float]] = field(default_factory=list)
    label_rect: Rect | None = None
    label_w: float = 0.0
    label_h: float = 0.0


@dataclass
class Spec:
    path: Path
    meta: dict
    groups: dict[str, Group]
    nodes: dict[str, Node]
    edges: list[Edge]

    def ports(self) -> dict[str, Port]:
        out = {p.id: p for n in self.nodes.values() for p in n.ports}
        out.update({p.id: p for g in self.groups.values() for p in g.pins})
        return out

    def owner_rect(self, port: Port) -> Rect:
        return self.groups[port.node].rect if port.inner else self.nodes[port.node].rect

    def port_ancestors(self, port: Port) -> list[str]:
        """Các nhóm bao quanh một đầu cạnh (với chân của nhóm thì gồm chính nhóm đó)."""
        return self.ancestors(port.node if port.inner else self.nodes[port.node].group)

    def ancestors(self, gid: str | None) -> list[str]:
        out = []
        while gid is not None:
            out.append(gid)
            gid = self.groups[gid].parent
        return out


def load_spec(path: Path) -> Spec:
    path = Path(path)
    raw = yaml.safe_load(path.read_text(encoding="utf-8"))
    if not isinstance(raw, dict):
        raise SpecError([f"{path.name}: gốc phải là mapping"])
    errs = [f"{path.name}: {'/'.join(map(str, e.path)) or '(gốc)'}: {e.message}"
            for e in jsonschema.Draft202012Validator(SCHEMA).iter_errors(raw)]
    if errs:
        raise SpecError(sorted(errs))
    meta = dict(raw["diagram"])
    meta.setdefault("kind", "block")
    meta.setdefault("direction", "right")
    meta.setdefault("legend", True)
    meta["fit"] = {"page": (meta.get("fit") or {}).get("page", "landscape")}
    if meta["id"] != path.name.removesuffix(".dgm.yml"):
        errs.append(f"diagram.id '{meta['id']}' phải trùng tên file '{path.name.removesuffix('.dgm.yml')}'")

    groups: dict[str, Group] = {}
    for g in raw.get("groups", []):
        if g["id"] in groups:
            errs.append(f"nhóm trùng id '{g['id']}'")
        groups[g["id"]] = Group(g["id"], g["label"], g.get("class", "ip"), g.get("group"))
        seen_pins: set[str] = set()
        for pin in g.get("pins", []):
            if pin["id"] in seen_pins:
                errs.append(f"chân trùng '{g['id']}.{pin['id']}'")
            seen_pins.add(pin["id"])
            groups[g["id"]].pins.append(Port(f"{g['id']}.{pin['id']}", g["id"], pin["side"], pin["label"], inner=True))
    nodes: dict[str, Node] = {}
    for n in raw["nodes"]:
        if n["id"] in nodes or n["id"] in groups:
            errs.append(f"id trùng '{n['id']}'")
        node = Node(n["id"], n["label"], list(n.get("sub", [])), n.get("class", "logic"), n.get("group"),
                    bool(n.get("mono", False)), bool(n.get("bar", False)), n.get("width"), n.get("height"))
        seen = set()
        for p in n.get("ports", []):
            if p["id"] in seen:
                errs.append(f"cổng trùng '{n['id']}.{p['id']}'")
            seen.add(p["id"])
            node.ports.append(Port(f"{n['id']}.{p['id']}", n["id"], p["side"], p.get("label", "")))
        nodes[n["id"]] = node
    for g in groups.values():
        if g.parent is not None and g.parent not in groups:
            errs.append(f"nhóm '{g.id}': nhóm cha '{g.parent}' không tồn tại")
    for gid in groups:                                   # phát hiện vòng
        seen, cur = set(), gid
        while cur is not None and cur in groups:
            if cur in seen:
                errs.append(f"nhóm '{gid}': vòng lồng nhau")
                break
            seen.add(cur)
            cur = groups[cur].parent
    for n in nodes.values():
        if n.group is not None and n.group not in groups:
            errs.append(f"nút '{n.id}': nhóm '{n.group}' không tồn tại")

    direction = meta["direction"]
    out_side, in_side = ("east", "west") if direction == "right" else ("south", "north")
    edges: list[Edge] = []
    allports = {p.id for n in nodes.values() for p in n.ports} | {p.id for g in groups.values() for p in g.pins}
    for i, e in enumerate(raw.get("edges", [])):
        ends = []
        for key, side in (("from", out_side), ("to", in_side)):
            ref = e[key]
            nid = ref.split(".")[0]
            if nid in groups:
                if "." not in ref or ref not in allports:
                    errs.append(f"cạnh {i}: '{ref}' phải là chân 'nhóm.chân' đã khai báo trong pins của nhóm")
                ends.append(ref)
                continue
            if nid not in nodes:
                errs.append(f"cạnh {i}: '{ref}' trỏ tới nút không tồn tại")
                ends.append(ref)
                continue
            if "." in ref:
                if ref not in allports:
                    errs.append(f"cạnh {i}: cổng '{ref}' không tồn tại")
                ends.append(ref)
            else:                                        # cổng tự động, mỗi đầu cạnh một cổng riêng
                pid = f"{nid}.__{'s' if key == 'from' else 'd'}{i}"
                nodes[nid].ports.append(Port(pid, nid, side, "", auto=True))
                ends.append(pid)
        edges.append(Edge(f"e{i}", ends[0], ends[1], e.get("label", ""), e.get("class", "data"),
                          e.get("dir", "forward"), e.get("net", "")))
    for n in nodes.values():
        if n.bar and any(p.auto for p in n.ports):
            errs.append(f"nút thanh '{n.id}': mọi đầu cạnh phải nối vào cổng khai báo (không dùng cổng tự động)")
    if errs:
        raise SpecError(errs)
    return Spec(path, meta, groups, nodes, edges)
