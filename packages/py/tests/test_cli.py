import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
PKG = HERE.parents[1]
ROOT = HERE.parents[3]
if str(PKG) not in sys.path:
    sys.path.insert(0, str(PKG))

FIXTURES = ROOT / "conformance" / "fixtures"
GOLDEN = HERE.parent / "golden"
EXAMPLE = PKG / "examples" / "sample.py"
SAMPLE_JSON = PKG / "examples" / "sample.json"
SAMPLE_REPO = PKG / "examples" / "sample.repo"


def run_cli(*args, cwd=None):
    env = dict(os.environ)
    env["PYTHONPATH"] = str(PKG) + os.pathsep + env.get("PYTHONPATH", "")
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return subprocess.run(
        [sys.executable, "-m", "domain_ts.cli", *args],
        cwd=str(cwd or ROOT),
        env=env,
        capture_output=True,
        text=True,
    )


class CliTest(unittest.TestCase):
    def test_check_accepts_valid_fixture(self):
        result = run_cli("check", "--map", str(FIXTURES / "valid.json"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "ok: 6 nodes, 2 areas")
        self.assertEqual(result.stderr, "")

    def test_check_reports_problem_strings_and_exits_nonzero(self):
        result = run_cli("check", "--map", str(FIXTURES / "problems.json"))
        self.assertEqual(result.returncode, 1)
        self.assertEqual(
            result.stderr.splitlines(),
            [
                "problem: duplicate key: alpha-node-sub",
                "problem: illegal status: alpha-node-sub = bogus",
                "problem: missing expect: alpha-node-sub",
                "problem: missing entry: alpha-broken",
                "problem: missing expect: alpha-broken",
                "problem: missing entry: alpha-noentry",
                "problem: dangling dependsOn: alpha-dep -> alpha-ghost",
            ],
        )

    def test_check_statuses_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "map.json"
            path.write_text(
                json.dumps(
                    {
                        "version": 1,
                        "map": {
                            "a": {
                                "name": "A",
                                "nodes": {
                                    "x": {"status": "custom", "entry": "x", "expect": "x"}
                                },
                            }
                        },
                        "statuses": ["live"],
                    }
                ),
                encoding="utf-8",
            )
            self.assertEqual(run_cli("check", "--map", str(path)).returncode, 1)
            ok = run_cli("check", "--map", str(path), "--statuses", "live,custom")
            self.assertEqual(ok.returncode, 0, ok.stderr)
            self.assertEqual(ok.stdout.strip(), "ok: 1 nodes, 1 areas")

    def test_drift_accepts_valid_and_reports_missing(self):
        ok = run_cli(
            "drift",
            "--map",
            str(FIXTURES / "valid.json"),
            "--repo",
            str(FIXTURES / "valid.repo"),
        )
        self.assertEqual(ok.returncode, 0, ok.stderr)
        self.assertIn("ok: every pointer still resolves", ok.stdout)

        bad = run_cli(
            "drift",
            "--map",
            str(FIXTURES / "drift.json"),
            "--repo",
            str(FIXTURES / "drift.repo"),
        )
        self.assertEqual(bad.returncode, 1)
        self.assertEqual(
            bad.stderr.splitlines(),
            [
                "drift: missing entry file: gateway-missing -> src/gone.ts",
                "drift: missing entry file: gateway-missing-symbol -> src/gone-symbol.ts",
                "drift: missing entry file: gateway-parent-child -> src/child-gone.ts",
            ],
        )

    def test_render_matches_golden(self):
        result = run_cli("render", "--map", str(FIXTURES / "valid.json"))
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = (GOLDEN / "valid.render.txt").read_text(encoding="utf-8")
        self.assertEqual(result.stdout, expected)

    def test_list_matches_golden(self):
        result = run_cli("list", "--map", str(FIXTURES / "valid.json"))
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = (GOLDEN / "valid.list.txt").read_text(encoding="utf-8")
        self.assertEqual(result.stdout, expected)

    def test_list_status_filter(self):
        result = run_cli(
            "list", "--map", str(FIXTURES / "valid.json"), "--status", "wip"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.stdout.splitlines(),
            ["storefront-catalog-sort [\u8fdb\u884c\u4e2d] \u2014 orders the grid"],
        )

    def test_flatten_subcommand(self):
        result = run_cli("flatten", "--map", str(FIXTURES / "order.json"))
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = json.loads(result.stdout)
        self.assertEqual(
            [(r["key"], r["depth"], r["parent"]) for r in rows],
            [
                ("zeta-second", 1, "zeta"),
                ("zeta-first", 1, "zeta"),
                ("zeta-first-b", 2, "zeta-first"),
                ("zeta-first-b-deep", 3, "zeta-first-b"),
                ("zeta-first-a", 2, "zeta-first"),
                ("alpha-only", 1, "alpha"),
            ],
        )

    def test_missing_map_and_invalid_map_exit_nonzero(self):
        missing = run_cli("check", "--map", str(ROOT / "does-not-exist.json"))
        self.assertEqual(missing.returncode, 1)
        self.assertIn("map not found:", missing.stderr)

        with tempfile.TemporaryDirectory() as tmp:
            bad = Path(tmp) / "bad.json"
            bad.write_text('{"version": 2, "map": {}}', encoding="utf-8")
            result = run_cli("check", "--map", str(bad))
            self.assertEqual(result.returncode, 1)
            self.assertIn("invalid canonical map:", result.stderr)
            self.assertIn("unsupported version 2", result.stderr)

    def test_example_builder_emits_canonical_json_accepted_by_cli(self):
        env = dict(os.environ)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        emitted = subprocess.run(
            [sys.executable, str(EXAMPLE), "--stdout"],
            cwd=str(ROOT),
            env=env,
            capture_output=True,
            text=True,
        )
        self.assertEqual(emitted.returncode, 0, emitted.stderr)
        self.assertEqual(
            emitted.stdout, SAMPLE_JSON.read_text(encoding="utf-8")
        )
        doc = json.loads(emitted.stdout)
        self.assertEqual(doc["version"], 1)
        self.assertEqual(list(doc["map"].keys()), ["storefront", "checkout", "data"])
        self.assertEqual(doc["statuses"], ["live", "wip"])
        self.assertEqual(doc["labels"], {"live": "\u53ef\u7528", "wip": "\u8fdb\u884c\u4e2d"})

        with tempfile.TemporaryDirectory() as tmp:
            out_path = Path(tmp) / "sample.json"
            written = subprocess.run(
                [sys.executable, str(EXAMPLE), "--out", str(out_path)],
                cwd=str(ROOT),
                env=env,
                capture_output=True,
                text=True,
            )
            self.assertEqual(written.returncode, 0, written.stderr)
            self.assertEqual(
                out_path.read_text(encoding="utf-8"), emitted.stdout
            )

            checked = run_cli("check", "--map", str(out_path))
            self.assertEqual(checked.returncode, 0, checked.stderr)
            self.assertEqual(checked.stdout.strip(), "ok: 6 nodes, 3 areas")

            drifted = run_cli("drift", "--map", str(out_path), "--repo", str(SAMPLE_REPO))
            self.assertEqual(drifted.returncode, 0, drifted.stderr)
            self.assertIn("ok: every pointer still resolves", drifted.stdout)

            rendered = run_cli("render", "--map", str(out_path))
            self.assertEqual(rendered.returncode, 0, rendered.stderr)
            self.assertEqual(
                rendered.stdout,
                (GOLDEN / "sample.render.txt").read_text(encoding="utf-8"),
            )

            listed = run_cli("list", "--map", str(out_path))
            self.assertEqual(listed.returncode, 0, listed.stderr)
            self.assertEqual(
                listed.stdout,
                (GOLDEN / "sample.list.txt").read_text(encoding="utf-8"),
            )

        checked_in = run_cli("check", "--map", str(SAMPLE_JSON))
        self.assertEqual(checked_in.returncode, 0, checked_in.stderr)
        self.assertEqual(checked_in.stdout.strip(), "ok: 6 nodes, 3 areas")
        drifted_in = run_cli(
            "drift", "--map", str(SAMPLE_JSON), "--repo", str(SAMPLE_REPO)
        )
        self.assertEqual(drifted_in.returncode, 0, drifted_in.stderr)


if __name__ == "__main__":
    unittest.main()