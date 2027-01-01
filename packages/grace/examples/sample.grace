// Native Grace builder example: emits packages/grace/examples/sample.json.
// Run from packages/grace: grace run examples/sample.grace > examples/sample.json

use std.io
use lib.Builder

fn build() -> Builder {
    var b = Builder.new()
    b.statuses(["live", "wip", "stub"])
    b.label("live", "可用")
    b.label("wip", "进行中")
    b.label("stub", "占位")

    b.area("storefront", "Storefront")
    b.node("home")
    b.status("live")
    b.does("landing page")
    b.entry("src/home.ts")
    b.expect("the landing page renders")

    b.node("catalog")
    b.status("live")
    b.does("browse every fish")
    b.entry_symbol("src/catalog.ts", "Catalog")
    b.depends_on(["storefront-home"])
    b.expect("an empty filter result shows the empty state")
    b.child("filter")
    b.status("live")
    b.does("narrows the catalog")
    b.entry("src/filter.ts")
    b.depends_on(["storefront-catalog"])
    b.expect("choosing salmon keeps only salmon")
    b.end()
    b.child("sort")
    b.status("wip")
    b.does("orders the grid")
    b.entry("src/sort.ts")
    b.depends_on(["storefront-catalog-filter"])
    b.expect("switching sort reorders the grid")
    b.end()

    b.node("promo")
    b.status("stub")
    b.does("seasonal banner")
    b.entry("src/promo.ts")
    b.expect("the banner hides when there is no promotion")

    b.area("data", "Data")
    b.node("schema")
    b.status("live")
    b.does("the tables behind the shop")
    b.entry("src/schema.sql")
    b.string_array("fields", ["fish", "stock"])
    b.expect("orders keep the price at the time of sale")
    b
}

fn main() -> i64 {
    let b = build()
    io.print(b.canonical_json())
    0
}
