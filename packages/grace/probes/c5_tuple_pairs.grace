// Candidate 5 — tuple pair list on the fish-shop slice (magic string keys).
use lib
use std.io
use std.str

enum Val {
    S(str),
    SS(StrVec),
    K(Vec[lib.Node]),
}

fn dup(s: str) -> str { str.slice(s, 0, str.len(s)) }

fn feature(take segment: str, take pairs: Vec[(str, Val)]) -> lib.Node {
    var flds: Vec[lib.Field] = []
    for take pair in pairs {
        let (name, val) = pair
        match val {
            Val.S(v) => flds.push(lib.field(dup(name), dup(v))),
            Val.SS(items) => flds.push(lib.string_array(dup(name), items)),
            Val.K(kids) => flds.push(lib.children(kids)),
        }
    }
    lib.node(dup(segment), flds)
}

fn build() -> lib.MapDoc {
    lib.MapDoc {
        statuses: StrVec.new(),
        labels: [],
        areas: [
            lib.Area {
                key: "storefront",
                name: "Storefront",
                nodes: [
                    feature("home", [
                        ("status", Val.S("live")),
                        ("does", Val.S("landing page: today's catch, opening hours, delivery radius")),
                        ("entry", Val.S("src/pages/index.tsx")),
                        ("expect", Val.S("today's catch lists the fish the shop actually has in stock")),
                    ]),
                    feature("catalog", [
                        ("status", Val.S("live")),
                        ("does", Val.S("browse every fish the shop sells, filterable and sortable")),
                        ("entry", Val.S("src/pages/catalog.tsx")),
                        ("expect", Val.S("an empty filter result shows the empty state, not a blank page")),
                        ("children", Val.K([
                            feature("filter", [
                                ("status", Val.S("live")),
                                ("does", Val.S("narrows the catalog by species and by availability")),
                                ("entry", Val.S("src/components/CatalogFilters.tsx")),
                                ("expect", Val.S("choosing salmon drops the URL into the filter and the grid to salmon only")),
                            ]),
                            feature("sort", [
                                ("status", Val.S("live")),
                                ("does", Val.S("orders the grid by price per kg or by arrival date")),
                                ("entry", Val.S("src/components/CatalogSort.tsx")),
                                ("expect", Val.S("switching to arrival reorders the first row and writes sort=arrival to the URL")),
                            ]),
                        ])),
                    ]),
                    feature("product", [
                        ("status", Val.S("live")),
                        ("does", Val.S("one fish: photos, price per kg, origin, stock badge")),
                        ("entry", Val.S("src/pages/product/[slug].tsx")),
                        ("api", Val.S("GET /api/products/:slug")),
                        ("expect", Val.S("an unknown slug returns 404 with the not-found page, not a 500")),
                        ("children", Val.K([
                            feature("price-by-weight", [
                                ("status", Val.S("live")),
                                ("does", Val.S("price recalculates as the customer picks a weight")),
                                ("entry", Val.S("src/components/WeightPicker.tsx")),
                                ("expect", Val.S("picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents")),
                            ]),
                            feature("stock-badge", [
                                ("status", Val.S("live")),
                                ("does", Val.S("shows sold out or the remaining kilos, from the inventory service")),
                                ("entry", Val.S("src/components/StockBadge.tsx")),
                                ("api", Val.S("GET /api/products/:slug/stock")),
                                ("expect", Val.S("a fish with zero stock shows sold out and the add-to-cart button is disabled")),
                            ]),
                        ])),
                    ]),
                    feature("cart", [
                        ("status", Val.S("live")),
                        ("does", Val.S("the basket: line items, subtotal, checkout entry")),
                        ("entry", Val.S("src/pages/cart.tsx")),
                        ("api", Val.S("GET /api/cart")),
                        ("expect", Val.S("reloading the cart page keeps the same line items")),
                        ("children", Val.K([
                            feature("line-items", [
                                ("status", Val.S("live")),
                                ("does", Val.S("change weight or remove a line, subtotal follows")),
                                ("entry", Val.S("src/components/CartLineItem.tsx")),
                                ("api", Val.S("PATCH /api/cart/items/:id")),
                                ("expect", Val.S("removing the last line shows the empty cart and disables checkout")),
                            ]),
                        ])),
                    ]),
                ],
            },
            lib.Area {
                key: "checkout",
                name: "Checkout",
                nodes: [
                    feature("address", [
                        ("status", Val.S("live")),
                        ("does", Val.S("delivery address, validated against the shop's delivery radius")),
                        ("entry", Val.S("src/pages/checkout/address.tsx")),
                        ("expect", Val.S("an out-of-radius postal code is rejected before the customer reaches payment")),
                    ]),
                    feature("slot", [
                        ("status", Val.S("wip")),
                        ("does", Val.S("pick a delivery window from what the van can actually carry")),
                        ("entry", Val.S("src/pages/checkout/slot.tsx")),
                        ("expect", Val.S("a full window is greyed out; the next available one is preselected")),
                        ("gaps", Val.SS(["capacity numbers are hard-coded in the UI today"])),
                    ]),
                    feature("payment", [
                        ("status", Val.S("live")),
                        ("does", Val.S("card payment, or cash on delivery for local orders")),
                        ("entry", Val.S("src/server.ts")),
                        ("api", Val.S("POST /api/checkout")),
                        ("expect", Val.S("a declined card keeps the cart intact and shows the decline reason")),
                        ("children", Val.K([
                            feature("payment-intent", [
                                ("status", Val.S("live")),
                                ("does", Val.S("server creates the intent, returns the client secret, never the card data")),
                                ("entry", Val.S("src/server.ts")),
                                ("api", Val.S("POST /api/payments/intent")),
                                ("expect", Val.S("the response carries a client secret and no card fields")),
                            ]),
                            feature("webhook", [
                                ("status", Val.S("live")),
                                ("does", Val.S("payment provider callback flips the order to paid and triggers fulfilment")),
                                ("entry", Val.S("src/server.ts")),
                                ("api", Val.S("POST /api/webhooks/payment")),
                                ("expect", Val.S("a replayed webhook is idempotent: the order stays paid and no second email goes out")),
                            ]),
                        ])),
                    ]),
                ],
            },
            lib.Area {
                key: "account",
                name: "Account",
                nodes: [
                    feature("login", [
                        ("status", Val.S("live")),
                        ("does", Val.S("email plus one-time code, no password to remember")),
                        ("entry", Val.S("src/pages/login.tsx")),
                        ("api", Val.S("POST /api/auth/login")),
                        ("expect", Val.S("an expired code is rejected with a message that says so")),
                    ]),
                    feature("orders", [
                        ("status", Val.S("live")),
                        ("does", Val.S("order history with the delivery status of each order")),
                        ("entry", Val.S("src/pages/orders.tsx")),
                        ("api", Val.S("GET /api/orders")),
                        ("expect", Val.S("a signed-out visitor is redirected to login instead of seeing an empty list")),
                        ("children", Val.K([
                            feature("reorder", [
                                ("status", Val.S("live")),
                                ("does", Val.S("puts a past order's lines back in the cart, at today's prices")),
                                ("entry", Val.S("src/server.ts")),
                                ("api", Val.S("POST /api/orders/:id/reorder")),
                                ("expect", Val.S("reordering an item that is now sold out drops that line and says which one")),
                            ]),
                        ])),
                    ]),
                ],
            },
            lib.Area {
                key: "admin",
                name: "Admin",
                nodes: [
                    feature("inventory", [
                        ("status", Val.S("staff")),
                        ("does", Val.S("what came off the boat today, and what is left on the ice")),
                        ("entry", Val.S("src/pages/admin/inventory.tsx")),
                        ("expect", Val.S("a non-staff account gets 403 and the staff nav is absent")),
                        ("children", Val.K([
                            feature("catch-entry", [
                                ("status", Val.S("staff")),
                                ("does", Val.S("records a new delivery: species, kilos, landed price")),
                                ("entry", Val.S("src/server.ts")),
                                ("api", Val.S("POST /api/admin/catch")),
                                ("expect", Val.S("a saved catch shows up in the storefront within one refresh")),
                            ]),
                            feature("price-update", [
                                ("status", Val.S("staff")),
                                ("does", Val.S("changes the per-kg price for a species")),
                                ("entry", Val.S("src/server.ts")),
                                ("api", Val.S("PATCH /api/admin/prices/:species")),
                                ("expect", Val.S("the new price is on the product page and the cart keeps the price it quoted")),
                            ]),
                        ])),
                    ]),
                    feature("order-queue", [
                        ("status", Val.S("staff")),
                        ("does", Val.S("the packing list: paid orders waiting to go out today")),
                        ("entry", Val.S("src/pages/admin/orders.tsx")),
                        ("api", Val.S("GET /api/admin/orders?status=paid")),
                        ("expect", Val.S("marking an order packed removes it from the queue and notifies the customer")),
                    ]),
                ],
            },
            lib.Area {
                key: "data",
                name: "Data",
                nodes: [
                    feature("schema", [
                        ("status", Val.S("live")),
                        ("does", Val.S("the tables behind the shop")),
                        ("entry", Val.S("db/schema.sql")),
                        ("fields", Val.SS(["fish", "stock", "orders", "order_items", "customers"])),
                        ("expect", Val.S("order_items rows keep the price at the time of sale, not a foreign key to today's price")),
                    ]),
                ],
            },
        ],
    }
}

fn main() -> i64 {
    let doc = build()
    io.print(doc.canonical_json())
    0
}
