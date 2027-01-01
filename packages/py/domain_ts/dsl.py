"""Native builder and flatten for canonical feature maps.

Mirrors packages/ts/src/dsl.ts: nested objects derive flat keys by joining
area and segment names with "-", and flatten walks areas -> nodes -> children
in declaration order.

Two authoring surfaces build the same plain dicts:

- keyword arguments (the default): `define_map(storefront=area("Storefront",
  home=feature(status="live", ...)))`, with children nested by call through
  `nodes(...)`; hyphenated segment keys go through `**{"price-by-weight": ...}`.
- the ms1 dict API (escape hatch, kept callable): `make_dsl(statuses).area(name,
  nodes)`, `feature(node)`, `define_map(mapping)`.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable, Dict, Iterable, List, Optional


def dedup(items: Iterable[Any]) -> List[Any]:
    """De-duplicate preserving first-seen order (safe for unhashable values)."""
    out: List[Any] = []
    for item in items:
        if item not in out:
            out.append(item)
    return out


def nodes(**segments: Any) -> Dict[str, Any]:
    """Build a segment -> feature bag from keyword arguments, in call order.

    Children nest by call: `nodes(filter=feature(...), sort=feature(...))`.
    A segment that is not a Python identifier (for example "price-by-weight")
    is passed by unpacking: `nodes(**{"price-by-weight": feature(...)})`.
    """
    return dict(segments)


def area(
    name: str, nodes: Optional[Dict[str, Any]] = None, **segments: Any
) -> Dict[str, Any]:
    """Build an area from node keyword arguments or a nodes mapping.

    `area("Storefront", home=feature(...))` is the keyword form;
    `area("Storefront", {"home": feature(...)})` is the ms1 dict form.
    """
    if nodes is None:
        return {"name": name, "nodes": dict(segments)}
    if not segments:
        return {"name": name, "nodes": nodes}
    merged = dict(nodes)
    merged.update(segments)
    return {"name": name, "nodes": merged}


def feature(node: Optional[Dict[str, Any]] = None, **fields: Any) -> Dict[str, Any]:
    """Build a feature node from keyword fields or an ms1 node mapping.

    `feature(status="live", entry="src/home.ts", expect="...")` keeps the
    keyword order as the canonical field order; `children=nodes(...)` nests
    children by call. `feature({"status": "live", ...})` is the ms1 dict form.
    """
    if node is None:
        return dict(fields)
    if not fields:
        return node
    merged = dict(node)
    merged.update(fields)
    return merged


def define_map(
    mapping: Optional[Dict[str, Any]] = None, **areas: Any
) -> Dict[str, Any]:
    """Build a feature map from area keyword arguments or an ms1 mapping.

    `define_map(storefront=area(...), checkout=area(...))` is the keyword
    form; `define_map({"storefront": area(...)})` is the ms1 dict form.
    """
    if mapping is None:
        return dict(areas)
    if not areas:
        return mapping
    merged = dict(mapping)
    merged.update(areas)
    return merged


class Dsl:
    """Builder bound to a status vocabulary, like makeDsl<F>(statuses).

    The methods accept both the keyword surface and the ms1 dict surface.
    """

    def __init__(self, statuses: Iterable[str] = ()) -> None:
        self.statuses: List[str] = list(statuses)
        self._known = set(self.statuses)

    def nodes(self, **segments: Any) -> Dict[str, Any]:
        return nodes(**segments)

    def area(
        self, name: str, nodes: Optional[Dict[str, Any]] = None, **segments: Any
    ) -> Dict[str, Any]:
        return area(name, nodes, **segments)

    def feature(
        self, node: Optional[Dict[str, Any]] = None, **fields: Any
    ) -> Dict[str, Any]:
        return feature(node, **fields)

    def define_map(
        self, mapping: Optional[Dict[str, Any]] = None, **areas: Any
    ) -> Dict[str, Any]:
        return define_map(mapping, **areas)

    def is_status(self, value: Any) -> bool:
        return isinstance(value, str) and value in self._known


def make_dsl(statuses: Iterable[str] = ()) -> Dsl:
    return Dsl(statuses)


@dataclass(frozen=True)
class Flat:
    key: str
    area: str
    depth: int
    parent: str
    node: Dict[str, Any]


def flatten(mapping: Dict[str, Any]) -> List[Flat]:
    out: List[Flat] = []

    def walk(nodes: Dict[str, Any], path: List[str], area_key: str, parent: str) -> None:
        for segment in nodes.keys():
            node = nodes[segment]
            key = "-".join(path + [segment])
            out.append(Flat(key=key, area=area_key, depth=len(path), parent=parent, node=node))
            children = node.get("children") if isinstance(node, dict) else None
            if isinstance(children, dict) and children:
                walk(children, path + [segment], area_key, key)

    for area_key in mapping.keys():
        area_obj = mapping[area_key]
        nodes = area_obj.get("nodes", {}) if isinstance(area_obj, dict) else {}
        walk(nodes, [area_key], area_key, area_key)
    return out
