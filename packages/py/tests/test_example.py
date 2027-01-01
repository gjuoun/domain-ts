import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve()
PKG = HERE.parents[1]
if str(PKG) not in sys.path:
    sys.path.insert(0, str(PKG))

from domain_ts import flatten
from examples import sample


class SampleExampleTest(unittest.TestCase):
    def test_sample_example_matches_checked_in_canonical_json(self):
        checked_in = (PKG / "examples" / "sample.json").read_text(encoding="utf-8")
        self.assertEqual(sample.canonical_text(), checked_in)

    def test_sample_example_flattens_in_declaration_order(self):
        self.assertEqual(
            [row.key for row in flatten(sample.MAP)],
            [
                "storefront-home",
                "storefront-catalog",
                "storefront-catalog-filter",
                "storefront-catalog-sort",
                "checkout-cart",
                "data-schema",
            ],
        )


if __name__ == "__main__":
    unittest.main()
