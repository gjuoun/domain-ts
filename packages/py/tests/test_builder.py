import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
PKG = HERE.parents[1]
ROOT = HERE.parents[3]
if str(PKG) not in sys.path:
    sys.path.insert(0, str(PKG))

from domain_ts import (
    check,
    define_map,
    drift,
    feature,
    flatten,
    make_dsl,
    render,
    stringify_canonical,
    to_canonical,
)


def area(name, nodes):
    return {"name": name, "nodes": nodes}


class BuilderTest(unittest.TestCase):
    def setUp(self):
        self.dsl = make_dsl(["live", "wip"])

    def test_flatten_depth_first_declaration_order(self):
        mapping = define_map(
            {
                "zeta": area(
                    "Zeta",
                    {
                        "second": feature({"status": "live"}),
                        "first": feature(
                            {
                                "status": "live",
                                "children": {
                                    "b": feature(
                                        {
                                            "status": "live",
                                            "children": {"deep": feature({"status": "live"})},
                                        }
                                    ),
                                    "a": feature({"status": "live"}),
                                },
                            }
                        ),
                    },
                ),
                "alpha": area("Alpha", {"only": feature({"status": "live"})}),
            }
        )
        rows = flatten(mapping)
        self.assertEqual(
            [(r.key, r.area, r.depth, r.parent) for r in rows],
            [
                ("zeta-second", "zeta", 1, "zeta"),
                ("zeta-first", "zeta", 1, "zeta"),
                ("zeta-first-b", "zeta", 2, "zeta-first"),
                ("zeta-first-b-deep", "zeta", 3, "zeta-first-b"),
                ("zeta-first-a", "zeta", 2, "zeta-first"),
                ("alpha-only", "alpha", 1, "alpha"),
            ],
        )

    def test_flatten_keeps_duplicate_keys(self):
        mapping = define_map(
            {
                "a": area(
                    "A",
                    {
                        "b-c": feature({"status": "live", "entry": "x", "expect": "ok"}),
                        "b": feature(
                            {
                                "status": "live",
                                "entry": "y",
                                "expect": "ok",
                                "children": {
                                    "c": feature(
                                        {"status": "live", "entry": "z", "expect": "ok"}
                                    )
                                },
                            }
                        ),
                    },
                )
            }
        )
        rows = flatten(mapping)
        self.assertEqual([r.key for r in rows], ["a-b-c", "a-b", "a-b-c"])
        problems = check(mapping, ["live"])
        self.assertEqual(problems, ["duplicate key: a-b-c"])

    def test_native_builder_round_trips_through_canonical_json(self):
        mapping = define_map(
            {
                "store": area(
                    "Store",
                    {
                        "home": feature(
                            {
                                "status": "live",
                                "does": "landing page",
                                "entry": "packages/py/README.md",
                                "expect": "the page renders",
                            }
                        ),
                        "catalog": feature(
                            {
                                "status": "wip",
                                "entry": {"file": "packages/py/README.md", "symbol": "Tier1"},
                                "dependsOn": ["store-home"],
                                "expect": "filters narrow the grid",
                                "children": {
                                    "filter": feature(
                                        {
                                            "status": "live",
                                            "entry": "packages/py/README.md",
                                            "expect": "salmon keeps only salmon",
                                        }
                                    )
                                },
                            }
                        ),
                    },
                )
            }
        )
        labels = {"live": "\u53ef\u7528", "wip": "\u8fdb\u884c\u4e2d"}
        doc = to_canonical(mapping, labels=labels)
        self.assertEqual(doc["version"], 1)
        self.assertEqual(doc["statuses"], ["live", "wip"])
        self.assertEqual(doc["labels"], labels)
        self.assertEqual(list(doc.keys()), ["version", "map", "statuses", "labels"])
        self.assertEqual(list(doc["map"].keys()), ["store"])
        self.assertEqual(list(doc["map"]["store"]["nodes"].keys()), ["home", "catalog"])
        self.assertEqual(
            list(doc["map"]["store"]["nodes"]["catalog"].keys()),
            ["status", "entry", "dependsOn", "expect", "children"],
        )
        self.assertEqual(
            list(doc["map"]["store"]["nodes"]["catalog"]["children"].keys()), ["filter"]
        )

        text = stringify_canonical(doc)
        self.assertTrue(text.endswith("\n"))
        self.assertIn("\u53ef\u7528", text)  # labels stay utf-8, not \u escapes

        from domain_ts import from_canonical, parse_canonical

        loaded = parse_canonical(text)
        self.assertEqual(loaded.labels, labels)
        self.assertEqual(loaded.statuses, ["live", "wip"])
        self.assertEqual(flatten(loaded.map), flatten(mapping))
        self.assertEqual(check(loaded.map, loaded.statuses), check(mapping, doc["statuses"]))
        self.assertEqual(drift(loaded.map, str(ROOT)), drift(mapping, str(ROOT)))
        self.assertEqual(drift(loaded.map, str(ROOT)), [])
        self.assertEqual(render(loaded.map, labels), render(mapping, labels))
        self.assertEqual(from_canonical(doc).map, loaded.map)

    def test_make_dsl_is_status_gate(self):
        self.assertTrue(self.dsl.is_status("live"))
        self.assertFalse(self.dsl.is_status("bogus"))
        self.assertFalse(self.dsl.is_status(None))


if __name__ == "__main__":
    unittest.main()