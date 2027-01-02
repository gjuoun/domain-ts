// Candidate 6 — generic shape struct literals expanded with comptime Type.fields(T).
use lib
use std.io
use std.str

struct Base { pub status: str, pub does: str, pub entry: str, pub expect: str }
struct WithChildren { pub status: str, pub does: str, pub entry: str, pub expect: str, pub children: Vec[lib.Node] }
struct WithApi { pub status: str, pub does: str, pub entry: str, pub api: str, pub expect: str }
struct WithApiChildren { pub status: str, pub does: str, pub entry: str, pub api: str, pub expect: str, pub children: Vec[lib.Node] }
struct WithFields { pub status: str, pub does: str, pub entry: str, pub fields: StrVec, pub expect: str }
struct WithGaps { pub status: str, pub does: str, pub entry: str, pub expect: str, pub gaps: StrVec }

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

fn feature[T](segment: str, spec: T) -> lib.Node {
    var flds: Vec[lib.Field] = []
    comptime for f in Type.fields(T) {
        comptime if f.name == "fields" || f.name == "gaps" {
            flds.push(lib.string_array(dup(f.name), lib.copy_strings(spec.(f))))
        } else if f.name == "children" {
            flds.push(lib.children(dup_nodes(spec.(f))))
        } else {
            flds.push(lib.field(dup(f.name), dup(spec.(f))))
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
                    feature("home", Base {
                        status: "live",
                        does: "landing page: today's catch, opening hours, delivery radius",
                        entry: "src/pages/index.tsx",
                        expect: "today's catch lists the fish the shop actually has in stock",
                    }),
                    feature("catalog", WithChildren {
                        status: "live",
                        does: "browse every fish the shop sells, filterable and sortable",
                        entry: "src/pages/catalog.tsx",
                        expect: "an empty filter result shows the empty state, not a blank page",
                        children: [
                            feature("filter", Base {
                                status: "live",
                                does: "narrows the catalog by species and by availability",
                                entry: "src/components/CatalogFilters.tsx",
                                expect: "choosing salmon drops the URL into the filter and the grid to salmon only",
                            }),
                            feature("sort", Base {
                                status: "live",
                                does: "orders the grid by price per kg or by arrival date",
                                entry: "src/components/CatalogSort.tsx",
                                expect: "switching to arrival reorders the first row and writes sort=arrival to the URL",
                            }),
                        ],
                    }),
                    feature("product", WithApiChildren {
                        status: "live",
                        does: "one fish: photos, price per kg, origin, stock badge",
                        entry: "src/pages/product/[slug].tsx",
                        api: "GET /api/products/:slug",
                        expect: "an unknown slug returns 404 with the not-found page, not a 500",
                        children: [
                            feature("price-by-weight", Base {
                                status: "live",
                                does: "price recalculates as the customer picks a weight",
                                entry: "src/components/WeightPicker.tsx",
                                expect: "picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents",
                            }),
                            feature("stock-badge", WithApi {
                                status: "live",
                                does: "shows sold out or the remaining kilos, from the inventory service",
                                entry: "src/components/StockBadge.tsx",
                                api: "GET /api/products/:slug/stock",
                                expect: "a fish with zero stock shows sold out and the add-to-cart button is disabled",
                            }),
                        ],
                    }),
                    feature("cart", WithApiChildren {
                        status: "live",
                        does: "the basket: line items, subtotal, checkout entry",
                        entry: "src/pages/cart.tsx",
                        api: "GET /api/cart",
                        expect: "reloading the cart page keeps the same line items",
                        children: [
                            feature("line-items", WithApi {
                                status: "live",
                                does: "change weight or remove a line, subtotal follows",
                                entry: "src/components/CartLineItem.tsx",
                                api: "PATCH /api/cart/items/:id",
                                expect: "removing the last line shows the empty cart and disables checkout",
                            }),
                        ],
                    }),
                ],
            },
            lib.Area {
                key: "checkout",
                name: "Checkout",
                nodes: [
                    feature("address", Base {
                        status: "live",
                        does: "delivery address, validated against the shop's delivery radius",
                        entry: "src/pages/checkout/address.tsx",
                        expect: "an out-of-radius postal code is rejected before the customer reaches payment",
                    }),
                    feature("slot", WithGaps {
                        status: "wip",
                        does: "pick a delivery window from what the van can actually carry",
                        entry: "src/pages/checkout/slot.tsx",
                        expect: "a full window is greyed out; the next available one is preselected",
                        gaps: ["capacity numbers are hard-coded in the UI today"],
                    }),
                    feature("payment", WithApiChildren {
                        status: "live",
                        does: "card payment, or cash on delivery for local orders",
                        entry: "src/server.ts",
                        api: "POST /api/checkout",
                        expect: "a declined card keeps the cart intact and shows the decline reason",
                        children: [
                            feature("payment-intent", WithApi {
                                status: "live",
                                does: "server creates the intent, returns the client secret, never the card data",
                                entry: "src/server.ts",
                                api: "POST /api/payments/intent",
                                expect: "the response carries a client secret and no card fields",
                            }),
                            feature("webhook", WithApi {
                                status: "live",
                                does: "payment provider callback flips the order to paid and triggers fulfilment",
                                entry: "src/server.ts",
                                api: "POST /api/webhooks/payment",
                                expect: "a replayed webhook is idempotent: the order stays paid and no second email goes out",
                            }),
                        ],
                    }),
                ],
            },
            lib.Area {
                key: "account",
                name: "Account",
                nodes: [
                    feature("login", WithApi {
                        status: "live",
                        does: "email plus one-time code, no password to remember",
                        entry: "src/pages/login.tsx",
                        api: "POST /api/auth/login",
                        expect: "an expired code is rejected with a message that says so",
                    }),
                    feature("orders", WithApiChildren {
                        status: "live",
                        does: "order history with the delivery status of each order",
                        entry: "src/pages/orders.tsx",
                        api: "GET /api/orders",
                        expect: "a signed-out visitor is redirected to login instead of seeing an empty list",
                        children: [
                            feature("reorder", WithApi {
                                status: "live",
                                does: "puts a past order's lines back in the cart, at today's prices",
                                entry: "src/server.ts",
                                api: "POST /api/orders/:id/reorder",
                                expect: "reordering an item that is now sold out drops that line and says which one",
                            }),
                        ],
                    }),
                ],
            },
            lib.Area {
                key: "admin",
                name: "Admin",
                nodes: [
                    feature("inventory", WithChildren {
                        status: "staff",
                        does: "what came off the boat today, and what is left on the ice",
                        entry: "src/pages/admin/inventory.tsx",
                        expect: "a non-staff account gets 403 and the staff nav is absent",
                        children: [
                            feature("catch-entry", WithApi {
                                status: "staff",
                                does: "records a new delivery: species, kilos, landed price",
                                entry: "src/server.ts",
                                api: "POST /api/admin/catch",
                                expect: "a saved catch shows up in the storefront within one refresh",
                            }),
                            feature("price-update", WithApi {
                                status: "staff",
                                does: "changes the per-kg price for a species",
                                entry: "src/server.ts",
                                api: "PATCH /api/admin/prices/:species",
                                expect: "the new price is on the product page and the cart keeps the price it quoted",
                            }),
                        ],
                    }),
                    feature("order-queue", WithApi {
                        status: "staff",
                        does: "the packing list: paid orders waiting to go out today",
                        entry: "src/pages/admin/orders.tsx",
                        api: "GET /api/admin/orders?status=paid",
                        expect: "marking an order packed removes it from the queue and notifies the customer",
                    }),
                ],
            },
            lib.Area {
                key: "data",
                name: "Data",
                nodes: [
                    feature("schema", WithFields {
                        status: "live",
                        does: "the tables behind the shop",
                        entry: "db/schema.sql",
                        fields: ["fish", "stock", "orders", "order_items", "customers"],
                        expect: "order_items rows keep the price at the time of sale, not a foreign key to today's price",
                    }),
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
