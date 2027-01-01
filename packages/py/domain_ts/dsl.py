"""Native builder and flatten for canonical feature maps.

Mirrors packages/ts/src/dsl.ts: nested objects derive flat keys by joining
area and segment names with "-", and flatten walks areas -> nodes -> children
in declaration order.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Callable, Dict, Iterable, List


def dedup(items: Iterable[Any]) -> List[Any]:
    """De-duplicate preserving first-seen order (safe for unhashable values)."""
    out: List[Any] = []
    for item in items:
        if item not in out:
            out.append(item)
    return out


def area(name: str, nodes: Dict[str, Any]) -> Dict[str, Any]:
    return {"name": name, "nodes": nodes}


def feature(node: Dict[str, Any]) -> Dict[str, Any]:
    return node


def define_map(mapping: Dict[str, Any]) -> Dict[str, Any]:
    return mapping


class Dsl:
    """Builder bound to a status vocabulary, like makeDsl<F>(statuses)."""

    def __init__(self, statuses: Iterable[str] = ()) -> None:
        self.statuses: List[str] = list(statuses)
        self._known = set(self.statuses)

    def area(self, name: str, nodes: Dict[str, Any]) -> Dict[str, Any]:
        return area(name, nodes)

    def feature(self, node: Dict[str, Any]) -> Dict[str, Any]:
        return feature(node)

    def define_map(self, mapping: Dict[str, Any]) -> Dict[str, Any]:
        return define_map(mapping)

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