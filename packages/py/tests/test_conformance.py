import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
PKG = HERE.parents[1]
ROOT = HERE.parents[3]
if str(PKG) not in sys.path:
    sys.path.insert(0, str(PKG))

from domain_ts import check, drift, flatten, from_canonical

FIXTURES = ROOT / "conformance" / "fixtures"


class ConformanceTest(unittest.TestCase):
    def fixture_names(self):
        return sorted(
            path.name[: -len(".json")]
            for path in FIXTURES.glob("*.json")
            if not path.name.endswith(".expected.json")
        )

    def load(self, name):
        doc = json.loads((FIXTURES / ("%s.json" % name)).read_text(encoding="utf-8"))
        expected = json.loads(
            (FIXTURES / ("%s.expected.json" % name)).read_text(encoding="utf-8")
        )
        return from_canonical(doc), expected

    def test_fixtures_present(self):
        self.assertEqual(
            self.fixture_names(), ["drift", "empty", "order", "problems", "valid"]
        )

    def test_flatten_check_drift_match_expected(self):
        for name in self.fixture_names():
            with self.subTest(fixture=name):
                loaded, expected = self.load(name)
                rows = [
                    {
                        "key": row.key,
                        "area": row.area,
                        "depth": row.depth,
                        "parent": row.parent or "",
                    }
                    for row in flatten(loaded.map)
                ]
                self.assertEqual(rows, expected["flatten"])
                self.assertEqual(sorted(set(row["key"] for row in rows)), expected["keys"])
                self.assertEqual(
                    sorted(check(loaded.map, loaded.statuses)), expected["check"]
                )
                repo = FIXTURES / ("%s.repo" % name)
                if not repo.exists():
                    repo = FIXTURES / "empty.repo"
                self.assertEqual(sorted(drift(loaded.map, str(repo))), expected["drift"])

    def test_problems_problem_strings_are_byte_identical_and_ordered(self):
        loaded, _ = self.load("problems")
        self.assertEqual(
            check(loaded.map, loaded.statuses),
            [
                "duplicate key: alpha-node-sub",
                "illegal status: alpha-node-sub = bogus",
                "missing expect: alpha-node-sub",
                "missing entry: alpha-broken",
                "missing expect: alpha-broken",
                "missing entry: alpha-noentry",
                "dangling dependsOn: alpha-dep -> alpha-ghost",
            ],
        )

    def test_problems_drift_strings(self):
        loaded, _ = self.load("problems")
        self.assertEqual(
            drift(loaded.map, str(FIXTURES / "problems.repo")),
            ["missing entry file: alpha-node-sub -> src/missing.ts"],
        )


if __name__ == "__main__":
    unittest.main()