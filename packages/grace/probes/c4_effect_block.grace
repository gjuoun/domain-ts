// Candidate 4 — algebraic-effect block builder on the fish-shop slice.
use lib
use std.io
use std.str

effect Fields {
    sync fn status(value: str)
    sync fn does(value: str)
    sync fn entry(value: str)
    sync fn api(value: str)
    sync fn fields(value: StrVec)
    sync fn expect(value: str)
    sync fn gaps(value: StrVec)
    sync fn children(nodes: Vec[lib.Node])
}

fn dup(s: str) -> str { str.slice(s, 0, str.len(s)) }

fn dup_fields(fs: Vec[lib.Field]) -> Vec[lib.Field] {
    var out: Vec[lib.Field] = []
    var i: i64 = 0
    while i < fs.len() {
        let f = fs[i]
        let kids = dup_nodes(f.children)
        out.push(lib.Field { name: dup(f.name), kind: f.kind, value: dup(f.value), children: kids })
        i += 1
    }
    out
}

fn dup_nodes(ns: Vec[lib.Node]) -> Vec[lib.Node] {
    var out: Vec[lib.Node] = []
    var i: i64 = 0
    while i < ns.len() {
        let n = ns[i]
        let fs = dup_fields(n.fields)
        out.push(lib.Node { segment: dup(n.segment), fields: fs })
        i += 1
    }
    out
}

fn feature(take segment: str, body: fn() -> () with Fields) -> lib.Node {
    var flds: Vec[lib.Field] = []
    handle { body() } with Fields {
        sync fn status(value: str) { flds.push(lib.status(dup(value))) }
        sync fn does(value: str) { flds.push(lib.does(dup(value))) }
        sync fn entry(value: str) { flds.push(lib.entry(dup(value))) }
        sync fn api(value: str) { flds.push(lib.field("api", dup(value))) }
        sync fn fields(value: StrVec) { flds.push(lib.string_array("fields", lib.copy_strings(value))) }
        sync fn expect(value: str) { flds.push(lib.expect(dup(value))) }
        sync fn gaps(value: StrVec) { flds.push(lib.string_array("gaps", lib.copy_strings(value))) }
        sync fn children(nodes: Vec[lib.Node]) { flds.push(lib.children(dup_nodes(nodes))) }
    }
    lib.node(segment, flds)
}

handler DrainFields for Fields {
    sync fn status(value: str) {}
    sync fn does(value: str) {}
    sync fn entry(value: str) {}
    sync fn api(value: str) {}
    sync fn fields(value: StrVec) {}
    sync fn expect(value: str) {}
    sync fn gaps(value: StrVec) {}
    sync fn children(nodes: Vec[lib.Node]) {}
}

fn build() -> lib.MapDoc with Fields {
    lib.MapDoc {
        statuses: StrVec.new(),
        labels: [],
        areas: [
            lib.Area {
                key: "storefront",
                name: "Storefront",
                nodes: [
                    feature("home", || {
                        Fields.status("live")
                        Fields.does("landing page: today's catch, opening hours, delivery radius")
                        Fields.entry("src/pages/index.tsx")
                        Fields.expect("today's catch lists the fish the shop actually has in stock")
                    }),
                    feature("catalog", || {
                        Fields.status("live")
                        Fields.does("browse every fish the shop sells, filterable and sortable")
                        Fields.entry("src/pages/catalog.tsx")
                        Fields.expect("an empty filter result shows the empty state, not a blank page")
                        Fields.children([
                            feature("filter", || {
                                Fields.status("live")
                                Fields.does("narrows the catalog by species and by availability")
                                Fields.entry("src/components/CatalogFilters.tsx")
                                Fields.expect("choosing salmon drops the URL into the filter and the grid to salmon only")
                            }),
                            feature("sort", || {
                                Fields.status("live")
                                Fields.does("orders the grid by price per kg or by arrival date")
                                Fields.entry("src/components/CatalogSort.tsx")
                                Fields.expect("switching to arrival reorders the first row and writes sort=arrival to the URL")
                            }),
                        ])
                    }),
                    feature("product", || {
                        Fields.status("live")
                        Fields.does("one fish: photos, price per kg, origin, stock badge")
                        Fields.entry("src/pages/product/[slug].tsx")
                        Fields.api("GET /api/products/:slug")
                        Fields.expect("an unknown slug returns 404 with the not-found page, not a 500")
                        Fields.children([
                            feature("price-by-weight", || {
                                Fields.status("live")
                                Fields.does("price recalculates as the customer picks a weight")
                                Fields.entry("src/components/WeightPicker.tsx")
                                Fields.expect("picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents")
                            }),
                            feature("stock-badge", || {
                                Fields.status("live")
                                Fields.does("shows sold out or the remaining kilos, from the inventory service")
                                Fields.entry("src/components/StockBadge.tsx")
                                Fields.api("GET /api/products/:slug/stock")
                                Fields.expect("a fish with zero stock shows sold out and the add-to-cart button is disabled")
                            }),
                        ])
                    }),
                    feature("cart", || {
                        Fields.status("live")
                        Fields.does("the basket: line items, subtotal, checkout entry")
                        Fields.entry("src/pages/cart.tsx")
                        Fields.api("GET /api/cart")
                        Fields.expect("reloading the cart page keeps the same line items")
                        Fields.children([
                            feature("line-items", || {
                                Fields.status("live")
                                Fields.does("change weight or remove a line, subtotal follows")
                                Fields.entry("src/components/CartLineItem.tsx")
                                Fields.api("PATCH /api/cart/items/:id")
                                Fields.expect("removing the last line shows the empty cart and disables checkout")
                            }),
                        ])
                    }),
                ],
            },
            lib.Area {
                key: "checkout",
                name: "Checkout",
                nodes: [
                    feature("address", || {
                        Fields.status("live")
                        Fields.does("delivery address, validated against the shop's delivery radius")
                        Fields.entry("src/pages/checkout/address.tsx")
                        Fields.expect("an out-of-radius postal code is rejected before the customer reaches payment")
                    }),
                    feature("slot", || {
                        Fields.status("wip")
                        Fields.does("pick a delivery window from what the van can actually carry")
                        Fields.entry("src/pages/checkout/slot.tsx")
                        Fields.expect("a full window is greyed out; the next available one is preselected")
                        Fields.gaps(["capacity numbers are hard-coded in the UI today"])
                    }),
                    feature("payment", || {
                        Fields.status("live")
                        Fields.does("card payment, or cash on delivery for local orders")
                        Fields.entry("src/server.ts")
                        Fields.api("POST /api/checkout")
                        Fields.expect("a declined card keeps the cart intact and shows the decline reason")
                        Fields.children([
                            feature("payment-intent", || {
                                Fields.status("live")
                                Fields.does("server creates the intent, returns the client secret, never the card data")
                                Fields.entry("src/server.ts")
                                Fields.api("POST /api/payments/intent")
                                Fields.expect("the response carries a client secret and no card fields")
                            }),
                            feature("webhook", || {
                                Fields.status("live")
                                Fields.does("payment provider callback flips the order to paid and triggers fulfilment")
                                Fields.entry("src/server.ts")
                                Fields.api("POST /api/webhooks/payment")
                                Fields.expect("a replayed webhook is idempotent: the order stays paid and no second email goes out")
                            }),
                        ])
                    }),
                ],
            },
            lib.Area {
                key: "account",
                name: "Account",
                nodes: [
                    feature("login", || {
                        Fields.status("live")
                        Fields.does("email plus one-time code, no password to remember")
                        Fields.entry("src/pages/login.tsx")
                        Fields.api("POST /api/auth/login")
                        Fields.expect("an expired code is rejected with a message that says so")
                    }),
                    feature("orders", || {
                        Fields.status("live")
                        Fields.does("order history with the delivery status of each order")
                        Fields.entry("src/pages/orders.tsx")
                        Fields.api("GET /api/orders")
                        Fields.expect("a signed-out visitor is redirected to login instead of seeing an empty list")
                        Fields.children([
                            feature("reorder", || {
                                Fields.status("live")
                                Fields.does("puts a past order's lines back in the cart, at today's prices")
                                Fields.entry("src/server.ts")
                                Fields.api("POST /api/orders/:id/reorder")
                                Fields.expect("reordering an item that is now sold out drops that line and says which one")
                            }),
                        ])
                    }),
                ],
            },
            lib.Area {
                key: "admin",
                name: "Admin",
                nodes: [
                    feature("inventory", || {
                        Fields.status("staff")
                        Fields.does("what came off the boat today, and what is left on the ice")
                        Fields.entry("src/pages/admin/inventory.tsx")
                        Fields.expect("a non-staff account gets 403 and the staff nav is absent")
                        Fields.children([
                            feature("catch-entry", || {
                                Fields.status("staff")
                                Fields.does("records a new delivery: species, kilos, landed price")
                                Fields.entry("src/server.ts")
                                Fields.api("POST /api/admin/catch")
                                Fields.expect("a saved catch shows up in the storefront within one refresh")
                            }),
                            feature("price-update", || {
                                Fields.status("staff")
                                Fields.does("changes the per-kg price for a species")
                                Fields.entry("src/server.ts")
                                Fields.api("PATCH /api/admin/prices/:species")
                                Fields.expect("the new price is on the product page and the cart keeps the price it quoted")
                            }),
                        ])
                    }),
                    feature("order-queue", || {
                        Fields.status("staff")
                        Fields.does("the packing list: paid orders waiting to go out today")
                        Fields.entry("src/pages/admin/orders.tsx")
                        Fields.api("GET /api/admin/orders?status=paid")
                        Fields.expect("marking an order packed removes it from the queue and notifies the customer")
                    }),
                ],
            },
            lib.Area {
                key: "data",
                name: "Data",
                nodes: [
                    feature("schema", || {
                        Fields.status("live")
                        Fields.does("the tables behind the shop")
                        Fields.entry("db/schema.sql")
                        Fields.fields(["fish", "stock", "orders", "order_items", "customers"])
                        Fields.expect("order_items rows keep the price at the time of sale, not a foreign key to today's price")
                    }),
                ],
            },
        ],
    }
}

fn main() -> i64 {
    let doc = with DrainFields { build() }
    io.print(doc.canonical_json())
    0
}
