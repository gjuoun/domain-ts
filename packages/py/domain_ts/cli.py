"""domain-ts-py CLI over canonical JSON documents."""
from __future__ import annotations

import json
import os
import sys
from typing import Any, Dict, List, Optional, Tuple

from . import __version__
from .canonical import parse_canonical
from .dsl import flatten
from .gates import check, drift, list_rows, render

USAGE = """domain-ts-py \u2014 feature map as a typed domain language

usage: domain-ts-py <command> --map docs/features/map.json [--repo .]

commands:
  render              print the generated markdown view (every field)
  check               structure gate: status, entry, expect, dangling dependsOn
  drift               pointer gate: every entry file exists
  flatten             print the flattened rows as JSON
  list                every key: key [status] \u2014 does (--status <s> filters)

options:
  --map <path>        canonical JSON map (default docs/features/map.json)
  --repo <path>       repo root for drift (default .)
  --statuses <a,b>    status vocabulary override
  --status <s>        status filter for list
  --version, -v       print the package version
  --help, -h          print this help
"""

VALUE_FLAGS = {"--map", "--repo", "--statuses", "--status", "--out"}


def _parse_args(argv: List[str]) -> Tuple[Dict[str, str], List[str]]:
    flags: Dict[str, str] = {}
    positional: List[str] = []
    index = 0
    while index < len(argv):
        arg = argv[index]
        if arg in VALUE_FLAGS:
            if index + 1 < len(argv):
                flags[arg] = argv[index + 1]
                index += 2
                continue
            index += 1
            continue
        if arg.startswith("--"):
            flags[arg] = "true"
        else:
            positional.append(arg)
        index += 1
    return flags, positional


def main(argv: Optional[List[str]] = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if "--help" in args or "-h" in args or (args and args[0] == "help"):
        print(USAGE)
        return 0
    if "--version" in args or "-v" in args:
        print(__version__)
        return 0

    flags, positional = _parse_args(args)
    sub = positional[0] if positional else "render"
    map_path = os.path.abspath(flags.get("--map", "docs/features/map.json"))
    repo_path = flags.get("--repo", ".")

    if sub not in ("render", "check", "drift", "flatten", "list"):
        print(
            "unknown subcommand: %s (render | check | drift | flatten | list)" % sub,
            file=sys.stderr,
        )
        return 1

    if not os.path.exists(map_path):
        print("map not found: %s" % map_path, file=sys.stderr)
        print("pass --map <path> to the canonical JSON map", file=sys.stderr)
        return 1

    try:
        with open(map_path, "r", encoding="utf-8") as handle:
            loaded = parse_canonical(handle.read())
    except Exception as err:  # noqa: BLE001 - report any parse/validation failure cleanly
        print("invalid canonical map: %s: %s" % (map_path, err), file=sys.stderr)
        return 1

    raw_statuses = flags.get("--statuses", "")
    if raw_statuses:
        vocabulary = [part.strip() for part in raw_statuses.split(",")]
    else:
        vocabulary = loaded.statuses

    if sub == "render":
        print(render(loaded.map, loaded.labels))
        return 0
    if sub == "check":
        problems = check(loaded.map, vocabulary)
        if problems:
            for problem in problems:
                print("problem: %s" % problem, file=sys.stderr)
            return 1
        print("ok: %d nodes, %d areas" % (len(flatten(loaded.map)), len(loaded.map)))
        return 0
    if sub == "drift":
        problems = drift(loaded.map, repo_path)
        if problems:
            for problem in problems:
                print("drift: %s" % problem, file=sys.stderr)
            return 1
        print("ok: every pointer still resolves in %s" % repo_path)
        return 0
    if sub == "flatten":
        rows = [
            {"key": row.key, "area": row.area, "depth": row.depth, "parent": row.parent}
            for row in flatten(loaded.map)
        ]
        print(json.dumps(rows, indent=2, ensure_ascii=False))
        return 0
    status_filter = flags.get("--status")
    print("\n".join(list_rows(loaded.map, loaded.labels, status_filter)))
    return 0


if __name__ == "__main__":
    sys.exit(main())