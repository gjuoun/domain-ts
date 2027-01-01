"""Canonical JSON document: convert, parse, validate, stringify.

Mirrors packages/ts/src/json.ts. Python dicts preserve insertion order, so
map / nodes / children member order survives load -> dump unchanged.
"""
from __future__ import annotations

import json
from dataclasses import dataclass
from typing import Any, Dict, Iterable, List, Optional

from .dsl import dedup, flatten
from .gates import _js_str, check, drift

CANONICAL_VERSION = 1


@dataclass
class LoadedCanonical:
    map: Dict[str, Any]
    labels: Dict[str, str]
    statuses: List[str]


def clone_json(value: Any) -> Any:
    if isinstance(value, list):
        return [clone_json(item) for item in value]
    if isinstance(value, dict):
        return {key: clone_json(item) for key, item in value.items()}
    return value


def _to_canonical_nodes(nodes: Dict[str, Any]) -> Dict[str, Any]:
    out: Dict[str, Any] = {}
    for segment, node in nodes.items():
        canonical: Dict[str, Any] = {}
        for field_name, value in node.items():
            if field_name == "children":
                if isinstance(value, dict):
                    canonical["children"] = _to_canonical_nodes(value)
                continue
            canonical[field_name] = clone_json(value)
        out[segment] = canonical
    return out


def to_canonical(
    mapping: Dict[str, Any],
    labels: Optional[Dict[str, Any]] = None,
    statuses: Optional[Iterable[str]] = None,
) -> Dict[str, Any]:
    canonical_map: Dict[str, Any] = {}
    for area_key, area_obj in mapping.items():
        if isinstance(area_obj, dict):
            name = area_obj["name"] if "name" in area_obj else area_key
            nodes = area_obj.get("nodes", {})
        else:
            name = area_key
            nodes = {}
        canonical_map[area_key] = {"name": name, "nodes": _to_canonical_nodes(nodes)}
    if statuses is not None:
        status_list = list(statuses)
    else:
        status_list = dedup(
            [row.node.get("status") for row in flatten(mapping) if isinstance(row.node, dict)]
        )
    doc: Dict[str, Any] = {
        "version": CANONICAL_VERSION,
        "map": canonical_map,
        "statuses": status_list,
    }
    if labels is not None:
        doc["labels"] = dict(labels)
    return doc


def _from_canonical_nodes(raw: Any, where: str) -> Dict[str, Any]:
    if not isinstance(raw, dict):
        raise ValueError("canonical map: %s must be an object" % where)
    out: Dict[str, Any] = {}
    for segment, value in raw.items():
        if not isinstance(value, dict):
            raise ValueError("canonical map: %s.%s must be an object" % (where, segment))
        node: Dict[str, Any] = {}
        for field_name, field_value in value.items():
            if field_name == "children":
                node["children"] = _from_canonical_nodes(
                    field_value, "%s.%s.children" % (where, segment)
                )
            else:
                node[field_name] = clone_json(field_value)
        out[segment] = node
    return out


def _version_text(doc: Dict[str, Any]) -> str:
    if "version" not in doc:
        return "undefined"
    return _js_str(doc["version"])


def from_canonical(doc: Any) -> LoadedCanonical:
    if not isinstance(doc, dict):
        raise ValueError("canonical map: document must be an object")
    version = doc.get("version")
    if isinstance(version, bool) or version != CANONICAL_VERSION:
        raise ValueError("canonical map: unsupported version %s" % _version_text(doc))
    raw_map = doc.get("map")
    if not isinstance(raw_map, dict):
        raise ValueError("canonical map: map must be an object")
    mapping: Dict[str, Any] = {}
    for area_key, area_value in raw_map.items():
        if not isinstance(area_value, dict):
            raise ValueError("canonical map: area %s must be an object" % area_key)
        name = area_value.get("name")
        name = name if isinstance(name, str) else area_key
        mapping[area_key] = {
            "name": name,
            "nodes": _from_canonical_nodes(area_value.get("nodes"), "map.%s.nodes" % area_key),
        }
    labels: Dict[str, str] = {}
    if "labels" in doc:
        raw_labels = doc["labels"]
        if not isinstance(raw_labels, dict):
            raise ValueError("canonical map: labels must be an object")
        for key, value in raw_labels.items():
            if isinstance(value, str):
                labels[key] = value
    if "statuses" in doc:
        raw_statuses = doc["statuses"]
        if not isinstance(raw_statuses, list) or any(
            not isinstance(item, str) for item in raw_statuses
        ):
            raise ValueError("canonical map: statuses must be an array of strings")
        statuses: List[str] = list(raw_statuses)
    else:
        statuses = dedup(
            [row.node.get("status") for row in flatten(mapping) if isinstance(row.node, dict)]
        )
    return LoadedCanonical(map=mapping, labels=labels, statuses=statuses)


def parse_canonical(text: str) -> LoadedCanonical:
    return from_canonical(json.loads(text))


def stringify_canonical(doc: Dict[str, Any]) -> str:
    return json.dumps(doc, indent=2, ensure_ascii=False) + "\n"


def flatten_json(doc: Any) -> List[Any]:
    return flatten(from_canonical(doc).map)


def check_json(doc: Any, statuses: Optional[Iterable[str]] = None) -> List[str]:
    loaded = from_canonical(doc)
    vocab = loaded.statuses if statuses is None else list(statuses)
    return check(loaded.map, vocab)


def drift_json(doc: Any, repo: str) -> List[str]:
    return drift(from_canonical(doc).map, repo)