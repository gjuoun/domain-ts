"""Tier1 gates (check, drift) and text views (render, list).

Problem strings and text formatting mirror packages/ts/src/gates.ts so that
Tier1 output is byte-identical to the TypeScript reference.
"""
from __future__ import annotations

import os
import re
from typing import Any, Dict, Iterable, List, Optional

from .dsl import Flat, dedup, flatten


def _js_number(value: float) -> str:
    if value != value:
        return "NaN"
    if value == float("inf"):
        return "Infinity"
    if value == float("-inf"):
        return "-Infinity"
    if value == 0:
        return "0"
    sign = "-" if value < 0 else ""
    text = repr(abs(value))
    if "e" in text:
        mantissa, exponent_text = text.split("e")
        exponent = int(exponent_text)
    else:
        mantissa, exponent = text, 0
    if "." in mantissa:
        int_part, frac_part = mantissa.split(".")
        digits = int_part + frac_part
        exponent -= len(frac_part)
    else:
        digits = mantissa
    digits = digits.lstrip("0")
    if not digits:
        return "0"
    trailing = len(digits) - len(digits.rstrip("0"))
    if trailing:
        digits = digits[:-trailing]
        exponent += trailing
    k = len(digits)
    n = k + exponent
    if k <= n <= 21:
        body = digits + "0" * (n - k)
    elif 0 < n <= 21:
        body = digits[:n] + "." + digits[n:]
    elif -6 < n <= 0:
        body = "0." + "0" * (-n) + digits
    else:
        exp = n - 1
        mant = digits[0] if k == 1 else digits[0] + "." + digits[1:]
        body = mant + "e" + ("+" if exp >= 0 else "-") + str(abs(exp))
    return sign + body


def _js_str(value: Any) -> str:
    if value is None:
        return "null"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, str):
        return value
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return _js_number(value)
    if isinstance(value, (list, tuple)):
        return ",".join("" if item is None else _js_str(item) for item in value)
    if isinstance(value, dict):
        return "[object Object]"
    return str(value)


def _js_truthy(value: Any) -> bool:
    if value is None or value is False:
        return False
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return value == value and value != 0
    if isinstance(value, str):
        return value != ""
    return True


def _is_empty(value: Any) -> bool:
    if value is None:
        return True
    if isinstance(value, str) and value == "":
        return True
    if isinstance(value, list) and len(value) == 0:
        return True
    return False


def _missing_expect(value: Any) -> bool:
    # Matches JavaScript truthiness of `!def.expect` for JSON values.
    if value is None or value is False:
        return True
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return value == 0
    if isinstance(value, str):
        return value == ""
    return False


def _status_template_text(node: Dict[str, Any]) -> str:
    # Template literal `${r.def.status}` in TypeScript.
    if "status" not in node:
        return "undefined"
    return _js_str(node["status"])


def _status_display(node: Dict[str, Any]) -> str:
    # String(def.status ?? "") in TypeScript.
    if "status" not in node or node["status"] is None:
        return ""
    return _js_str(node["status"])


def _known_statuses(vocab: Iterable[Any]) -> set:
    return set(item for item in vocab if isinstance(item, str))


def check(mapping: Dict[str, Any], statuses: Optional[Iterable[str]] = None) -> List[str]:
    rows = flatten(mapping)
    vocab = list(statuses) if statuses is not None else dedup(
        [row.node.get("status") for row in rows if isinstance(row.node, dict)]
    )
    known = _known_statuses(vocab)
    problems: List[str] = []
    keys = set()
    for row in rows:
        if row.key in keys:
            problems.append("duplicate key: " + row.key)
        keys.add(row.key)
        node = row.node if isinstance(row.node, dict) else {}
        status = node.get("status")
        if not (isinstance(status, str) and status in known):
            problems.append("illegal status: %s = %s" % (row.key, _status_template_text(node)))
        if _is_empty(node.get("entry")):
            problems.append("missing entry: " + row.key)
        if _missing_expect(node.get("expect")):
            problems.append("missing expect: " + row.key)
    if not rows:
        problems.append("empty map: no nodes")
    for row in rows:
        node = row.node if isinstance(row.node, dict) else {}
        deps = node.get("dependsOn")
        if deps is None:
            continue
        if isinstance(deps, str):
            items = deps
        elif isinstance(deps, list):
            items = deps
        else:
            problems.append("dangling dependsOn: %s -> %s" % (row.key, _js_str(deps)))
            continue
        for dep in items:
            if not (isinstance(dep, str) and dep in keys):
                problems.append("dangling dependsOn: %s -> %s" % (row.key, _js_str(dep)))
    return problems


def _file_of(value: Any) -> Optional[str]:
    if isinstance(value, str):
        return value
    if isinstance(value, dict) and "file" in value:
        file_value = value["file"]
        return file_value if isinstance(file_value, str) else None
    return None


def _expand_home(path: str) -> str:
    return re.sub(r"^~(?=/|$)", lambda _m: os.path.expanduser("~"), path)


def _join_repo(root: str, file_path: str) -> str:
    # Node's path.join concatenates even when the second part is absolute.
    return os.path.normpath(os.path.join(root, file_path.lstrip("/")))


def drift(mapping: Dict[str, Any], repo: str) -> List[str]:
    root = _expand_home(repo)
    out: List[str] = []
    for row in flatten(mapping):
        node = row.node if isinstance(row.node, dict) else {}
        entry_file = _file_of(node.get("entry"))
        if entry_file:
            if not os.path.exists(_join_repo(root, entry_file)):
                out.append("missing entry file: %s -> %s" % (row.key, entry_file))
    return out


def _pointer_text(value: Any) -> Optional[str]:
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        if "file" in value:
            file_value = value.get("file")
            symbol = value.get("symbol")
            if _js_truthy(symbol):
                left = file_value if isinstance(file_value, str) else _js_str(file_value)
                right = symbol if isinstance(symbol, str) else _js_str(symbol)
                return left + "#" + right
            if file_value is None:
                return None
            return file_value if isinstance(file_value, str) else _js_str(file_value)
        method = value.get("method")
        if _js_truthy(method):
            path = value.get("path")
            left = method if isinstance(method, str) else _js_str(method)
            right = path if isinstance(path, str) else _js_str(path)
            return left + " " + right
        path = value.get("path")
        if path is None:
            return None
        return path if isinstance(path, str) else _js_str(path)
    return None


def _inline_value(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, str):
        return value
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, (int, float)):
        return _js_number(value) if isinstance(value, float) else str(value)
    if isinstance(value, list):
        return " \u00b7 ".join(_inline_value(item) for item in value)
    if isinstance(value, dict):
        return " \u00b7 ".join("%s: %s" % (k, _inline_value(v)) for k, v in value.items())
    return str(value)


def _field_lines(name: str, value: Any, indent: str) -> List[str]:
    pad = indent + "  "
    if isinstance(value, list) and any(
        item is not None and isinstance(item, (dict, list)) for item in value
    ):
        lines = ["%s- %s:" % (pad, name)]
        for item in value:
            lines.append("%s  - %s" % (pad, _inline_value(item)))
        return lines
    parts = _inline_value(value).split("\n")
    lines = ["%s- %s: %s" % (pad, name, parts[0])]
    for line in parts[1:]:
        lines.append("%s  %s" % (pad, line))
    return lines


def _label(labels: Dict[str, Any], status: str) -> str:
    if status in labels and labels[status] is not None:
        value = labels[status]
        return value if isinstance(value, str) else _js_str(value)
    return status


def _node_lines(row: Flat, labels: Dict[str, Any], indent: str, with_children: bool) -> List[str]:
    node = row.node if isinstance(row.node, dict) else {}
    status = _status_display(node)
    lines = ["%s- `%s` [%s]" % (indent, row.key, _label(labels, status))]
    for name, value in node.items():
        if name in ("status", "children"):
            continue
        if name == "entry":
            entry = _pointer_text(value)
            if entry:
                lines.append("%s  - entry: %s" % (indent, entry))
            continue
        lines.extend(_field_lines(name, value, indent))
    if with_children and isinstance(node.get("children"), dict):
        kids = ["%s-%s" % (row.key, segment) for segment in node["children"].keys()]
        if kids:
            lines.append("%s  - children: %s" % (indent, " \u00b7 ".join(kids)))
    return lines


def render(mapping: Dict[str, Any], labels: Optional[Dict[str, Any]] = None) -> str:
    labels = labels or {}
    lines: List[str] = ["# feature map (generated \u2014 do not edit)", ""]
    area_key = ""
    for row in flatten(mapping):
        if row.area != area_key:
            area_key = row.area
            area_obj = mapping.get(area_key) if isinstance(mapping, dict) else None
            name = area_obj.get("name") if isinstance(area_obj, dict) else None
            if lines[-1] != "":
                lines.append("")
            if _js_truthy(name) and name != area_key:
                lines.append("## %s \u2014 %s" % (area_key, name))
            else:
                lines.append("## %s" % area_key)
            lines.append("")
        indent = "  " * max(0, row.depth - 1)
        lines.extend(_node_lines(row, labels, indent, False))
    return "\n".join(lines)


def _one_line(text: str, max_len: int = 120) -> str:
    flat = re.sub(r"\s+", " ", text).strip()
    if len(flat) > max_len:
        return flat[: max_len - 1] + "\u2026"
    return flat


def summary(row: Flat, labels: Optional[Dict[str, Any]] = None) -> str:
    labels = labels or {}
    node = row.node if isinstance(row.node, dict) else {}
    status = _status_display(node)
    does = node.get("does")
    expect = node.get("expect")
    if isinstance(does, str):
        text = does
    elif isinstance(expect, str):
        text = expect
    else:
        text = ""
    line = "%s [%s]" % (row.key, _label(labels, status))
    if text:
        line += " \u2014 " + _one_line(text)
    return line


def list_rows(
    mapping: Dict[str, Any],
    labels: Optional[Dict[str, Any]] = None,
    status: Optional[str] = None,
) -> List[str]:
    return [
        summary(row, labels)
        for row in flatten(mapping)
        if not status or (isinstance(row.node, dict) and row.node.get("status") == status)
    ]


def node_block(row: Flat, labels: Optional[Dict[str, Any]] = None) -> str:
    return "\n".join(_node_lines(row, labels or {}, "", True))