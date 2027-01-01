// Native Grace feature-map example: emits packages/grace/examples/sample.json.
// Run from packages/grace: grace run examples/sample.grace > examples/sample.json

use std.io
use lib.{MapDoc, area, node, label, status, does, entry, entry_symbol, depends_on, fields, expect, children}

fn build() -> MapDoc {
    MapDoc {
        statuses: ["live", "wip", "stub"],
        labels: [
            label("live", "可用"),
            label("wip", "进行中"),
            label("stub", "占位"),
        ],
        areas: [
            area("storefront", "Storefront", [
                node("home", [
                    status("live"),
                    does("landing page"),
                    entry("src/home.ts"),
                    expect("the landing page renders"),
                ]),
                node("catalog", [
                    status("live"),
                    does("browse every fish"),
                    entry_symbol("src/catalog.ts", "Catalog"),
                    depends_on(["storefront-home"]),
                    expect("an empty filter result shows the empty state"),
                    children([
                        node("filter", [
                            status("live"),
                            does("narrows the catalog"),
                            entry("src/filter.ts"),
                            depends_on(["storefront-catalog"]),
                            expect("choosing salmon keeps only salmon"),
                        ]),
                        node("sort", [
                            status("wip"),
                            does("orders the grid"),
                            entry("src/sort.ts"),
                            depends_on(["storefront-catalog-filter"]),
                            expect("switching sort reorders the grid"),
                        ]),
                    ]),
                ]),
                node("promo", [
                    status("stub"),
                    does("seasonal banner"),
                    entry("src/promo.ts"),
                    expect("the banner hides when there is no promotion"),
                ]),
            ]),
            area("data", "Data", [
                node("schema", [
                    status("live"),
                    does("the tables behind the shop"),
                    entry("src/schema.sql"),
                    fields(["fish", "stock"]),
                    expect("orders keep the price at the time of sale"),
                ]),
            ]),
        ],
    }
}

fn main() -> i64 {
    let doc = build()
    io.print(doc.canonical_json())
    0
}
