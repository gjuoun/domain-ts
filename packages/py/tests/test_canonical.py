import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
PKG = HERE.parents[1]
if str(PKG) not in sys.path:
    sys.path.insert(0, str(PKG))

from domain_ts import (
    check_json,
    drift_json,
    from_canonical,
    parse_canonical,
    stringify_canonical,
    to_canonical,
)


class CanonicalTest(unittest.TestCase):
    def test_rejects_invalid_documents_with_specified_messages(self):
        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 2, "map": {}})
        self.assertIn("unsupported version", str(ctx.exception))
        self.assertIn("2", str(ctx.exception))

        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 1, "map": []})
        self.assertEqual(str(ctx.exception), "canonical map: map must be an object")

        with self.assertRaises(ValueError) as ctx:
            from_canonical([])
        self.assertEqual(str(ctx.exception), "canonical map: document must be an object")

        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 1, "map": {"a": {"name": "A", "nodes": []}}})
        self.assertEqual(
            str(ctx.exception), "canonical map: map.a.nodes must be an object"
        )

        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 1, "map": {"a": {"name": "A", "nodes": {"x": 1}}}})
        self.assertEqual(
            str(ctx.exception), "canonical map: map.a.nodes.x must be an object"
        )

        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 1, "map": {}, "labels": None})
        self.assertEqual(str(ctx.exception), "canonical map: labels must be an object")

        with self.assertRaises(ValueError) as ctx:
            from_canonical({"version": 1, "map": {}, "statuses": [1]})
        self.assertEqual(
            str(ctx.exception), "canonical map: statuses must be an array of strings"
        )

    def test_absent_statuses_are_derived_in_flatten_order(self):
        doc = {
            "version": 1,
            "map": {
                "a": {
                    "name": "A",
                    "nodes": {
                        "x": {"status": "wip", "entry": "src/x.ts", "expect": "x"},
                        "y": {"status": "live", "entry": "src/y.ts", "expect": "y"},
                        "z": {
                            "status": "wip",
                            "entry": "src/z.ts",
                            "expect": "z",
                            "children": {
                                "c": {"status": "stub", "entry": "src/c.ts", "expect": "c"}
                            },
                        },
                    },
                }
            },
        }
        loaded = from_canonical(doc)
        self.assertEqual(loaded.statuses, ["wip", "live", "stub"])
        self.assertEqual(loaded.labels, {})

    def test_key_order_and_unknown_fields_survive_round_trip(self):
        text = (
            '{\n'
            '  "version": 1,\n'
            '  "map": {\n'
            '    "z": {\n'
            '      "name": "Zed",\n'
            '      "nodes": {\n'
            '        "second": {\n'
            '          "status": "live",\n'
            '          "entry": "src/b.ts",\n'
            '          "custom": {"b": 2, "a": [1, {"y": true, "x": null}]},\n'
            '          "expect": "ok"\n'
            '        },\n'
            '        "first": {"status": "live", "entry": "src/a.ts", "expect": "ok"}\n'
            '      }\n'
            '    },\n'
            '    "a": {"name": "A", "nodes": {}}\n'
            '  },\n'
            '  "statuses": ["live"]\n'
            '}\n'
        )
        loaded = parse_canonical(text)
        self.assertEqual(list(loaded.map.keys()), ["z", "a"])
        self.assertEqual(list(loaded.map["z"]["nodes"].keys()), ["second", "first"])
        node = loaded.map["z"]["nodes"]["second"]
        self.assertEqual(
            list(node["custom"].keys()), ["b", "a"]
        )
        self.assertEqual(list(node["custom"]["a"][1].keys()), ["y", "x"])
        self.assertEqual(node["custom"], {"b": 2, "a": [1, {"y": True, "x": None}]})

        dumped = stringify_canonical(
            to_canonical(loaded.map, labels=None, statuses=loaded.statuses)
        )
        self.assertIn('"custom": {', dumped)
        self.assertLess(dumped.index('"b": 2'), dumped.index('"a": ['))
        # re-parsing keeps the same member order
        reparsed = parse_canonical(dumped)
        self.assertEqual(list(reparsed.map.keys()), ["z", "a"])
        self.assertEqual(list(reparsed.map["z"]["nodes"].keys()), ["second", "first"])
        self.assertEqual(
            list(reparsed.map["z"]["nodes"]["second"]["custom"].keys()), ["b", "a"]
        )

    def test_check_json_and_drift_json(self):
        empty = {"version": 1, "map": {}, "statuses": ["live"]}
        self.assertEqual(check_json(empty), ["empty map: no nodes"])
        self.assertEqual(drift_json(empty, "/tmp"), [])
        self.assertEqual(check_json(empty, ["live"]), ["empty map: no nodes"])

        doc = {
            "version": 1,
            "map": {
                "a": {
                    "name": "A",
                    "nodes": {
                        "x": {
                            "status": "bogus",
                            "entry": "",
                            "dependsOn": ["a-ghost"],
                        }
                    },
                }
            },
            "statuses": ["live"],
        }
        self.assertEqual(
            check_json(doc),
            [
                "illegal status: a-x = bogus",
                "missing entry: a-x",
                "missing expect: a-x",
                "dangling dependsOn: a-x -> a-ghost",
            ],
        )
        # explicit override to the map's own status lets the status pass
        self.assertEqual(
            check_json(doc, ["bogus"]),
            [
                "missing entry: a-x",
                "missing expect: a-x",
                "dangling dependsOn: a-x -> a-ghost",
            ],
        )
        self.assertEqual(drift_json(doc, "/tmp"), [])


if __name__ == "__main__":
    unittest.main()