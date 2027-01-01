"""domain_ts: canonical feature-map builder and gates (Python port)."""
from __future__ import annotations

from .canonical import (
    CANONICAL_VERSION,
    LoadedCanonical,
    check_json,
    clone_json,
    drift_json,
    flatten_json,
    from_canonical,
    parse_canonical,
    stringify_canonical,
    to_canonical,
)
from .dsl import Dsl, Flat, area, dedup, define_map, feature, flatten, make_dsl, nodes
from .gates import check, drift, list_rows, node_block, render, summary

__version__ = "0.4.1"

__all__ = [
    "CANONICAL_VERSION",
    "Dsl",
    "Flat",
    "LoadedCanonical",
    "__version__",
    "area",
    "check",
    "check_json",
    "clone_json",
    "dedup",
    "define_map",
    "drift",
    "drift_json",
    "feature",
    "flatten",
    "flatten_json",
    "from_canonical",
    "list_rows",
    "make_dsl",
    "node_block",
    "nodes",
    "parse_canonical",
    "render",
    "stringify_canonical",
    "summary",
    "to_canonical",
]
