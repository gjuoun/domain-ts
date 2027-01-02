// Native Grace feature-map example: emits packages/grace/examples/sample.json.
// Run from packages/grace: grace run examples/sample.grace > examples/sample.json
// Nodes are generic shape struct literals: feature(segment, Shape { key: value, ... }).

use std.io
use lib.{MapDoc, EntrySymbol, ShapeBase, ShapeWithDependsOn, ShapeWithFields, ShapeWithEntrySymbolDependsOnChildren, area, feature, label}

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
                feature("home", ShapeBase {
                    status: "live",
                    does: "landing page",
                    entry: "src/home.ts",
                    expect: "the landing page renders",
                }),
                feature("catalog", ShapeWithEntrySymbolDependsOnChildren {
                    status: "live",
                    does: "browse every fish",
                    entrySymbol: EntrySymbol {
                        file: "src/catalog.ts",
                        symbol: "Catalog",
                    },
                    dependsOn: ["storefront-home"],
                    expect: "an empty filter result shows the empty state",
                    children: [
                        feature("filter", ShapeWithDependsOn {
                            status: "live",
                            does: "narrows the catalog",
                            entry: "src/filter.ts",
                            dependsOn: ["storefront-catalog"],
                            expect: "choosing salmon keeps only salmon",
                        }),
                        feature("sort", ShapeWithDependsOn {
                            status: "wip",
                            does: "orders the grid",
                            entry: "src/sort.ts",
                            dependsOn: ["storefront-catalog-filter"],
                            expect: "switching sort reorders the grid",
                        }),
                    ],
                }),
                feature("promo", ShapeBase {
                    status: "stub",
                    does: "seasonal banner",
                    entry: "src/promo.ts",
                    expect: "the banner hides when there is no promotion",
                }),
            ]),
            area("data", "Data", [
                feature("schema", ShapeWithFields {
                    status: "live",
                    does: "the tables behind the shop",
                    entry: "src/schema.sql",
                    fields: ["fish", "stock"],
                    expect: "orders keep the price at the time of sale",
                }),
            ]),
        ],
    }
}

fn main() -> i64 {
    let doc = build()
    io.print(doc.canonical_json())
    0
}
