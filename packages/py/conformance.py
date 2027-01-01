#!/usr/bin/env python3
"""Tier1 conformance runner for the Python package.

No TypeScript runtime is involved: this reads the shared spec fixtures in
conformance/fixtures/ and runs the Python package over them.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any, List

sys.path.insert(0, str(Path(__file__).resolve().parent))

from domain_ts import check, drift, flatten, from_canonical


def dumps(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False)


def diff(label: str, actual: Any, expected: Any) -> str:
    return "%s\n  expected: %s\n  actual:   %s" % (label, dumps(expected), dumps(actual))


def main() -> int:
    here = Path(__file__).resolve().parent
    fixtures_dir = here.parents[1] / "conformance" / "fixtures"
    empty_repo = fixtures_dir / "empty.repo"
    fixtures = sorted(
        path.name
        for path in fixtures_dir.glob("*.json")
        if not path.name.endswith(".expected.json")
    )
    if not fixtures:
        print("no conformance fixtures found in %s" % fixtures_dir, file=sys.stderr)
        return 1

    failed = 0
    for file_name in fixtures:
        name = file_name[: -len(".json")]
        failures: List[str] = []
        doc = json.loads((fixtures_dir / file_name).read_text(encoding="utf-8"))
        expected = json.loads(
            (fixtures_dir / ("%s.expected.json" % name)).read_text(encoding="utf-8")
        )
        loaded = from_canonical(doc)
        rows = [
            {"key": row.key, "area": row.area, "depth": row.depth, "parent": row.parent or ""}
            for row in flatten(loaded.map)
        ]
        keys = sorted(set(row["key"] for row in rows))
        problems = sorted(check(loaded.map, loaded.statuses))
        fixture_repo = fixtures_dir / ("%s.repo" % name)
        repo = fixture_repo if fixture_repo.exists() else empty_repo
        drift_problems = sorted(drift(loaded.map, str(repo)))

        if dumps(rows) != dumps(expected["flatten"]):
            failures.append(diff("flatten", rows, expected["flatten"]))
        if keys != expected["keys"]:
            failures.append(diff("keys", keys, expected["keys"]))
        if problems != expected["check"]:
            failures.append(diff("check", problems, expected["check"]))
        if drift_problems != expected["drift"]:
            failures.append(diff("drift", drift_problems, expected["drift"]))

        if failures:
            failed += 1
            print("FAIL %s" % name, file=sys.stderr)
            for failure in failures:
                print("  " + failure.replace("\n", "\n  "), file=sys.stderr)
        else:
            print(
                "ok %s (rows=%d, keys=%d, check=%d, drift=%d)"
                % (name, len(rows), len(keys), len(problems), len(drift_problems))
            )

    if failed:
        print("%d/%d fixture(s) failed" % (failed, len(fixtures)), file=sys.stderr)
        return 1
    print(
        "ok: %d Python Tier1 fixtures match expected (sorted problems, keys set)"
        % len(fixtures)
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())