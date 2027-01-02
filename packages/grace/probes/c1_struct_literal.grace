// Candidate 1 — struct literal with Option slots on the fish-shop slice.
// Every optional fish-shop key is still written explicitly (Some/None).
use std.prelude.{Option}
use lib
use std.io
use std.str

struct Spec {
    pub segment: str,
    pub status: Option[str],
    pub does: Option[str],
    pub entry: Option[str],
    pub api: Option[str],
    pub fields: Option[StrVec],
    pub expect: Option[str],
    pub children: Option[Vec[Spec]],
    pub gaps: Option[StrVec],
}

fn dup(s: str) -> str { str.slice(s, 0, str.len(s)) }

fn conv(spec: Spec) -> lib.Node {
    var flds: Vec[lib.Field] = []
    match spec.status {
        Option.Some(v) => flds.push(lib.status(dup(v))),
        Option.None => {},
    }
    match spec.does {
        Option.Some(v) => flds.push(lib.does(dup(v))),
        Option.None => {},
    }
    match spec.entry {
        Option.Some(v) => flds.push(lib.entry(dup(v))),
        Option.None => {},
    }
    match spec.api {
        Option.Some(v) => flds.push(lib.field("api", dup(v))),
        Option.None => {},
    }
    match spec.fields {
        Option.Some(v) => flds.push(lib.string_array("fields", lib.copy_strings(v))),
        Option.None => {},
    }
    match spec.expect {
        Option.Some(v) => flds.push(lib.expect(dup(v))),
        Option.None => {},
    }
    match spec.children {
        Option.Some(kids) => {
            var out: Vec[lib.Node] = []
            var i: i64 = 0
            while i < kids.len() {
                out.push(conv(kids[i]))
                i += 1
            }
            flds.push(lib.children(out))
        },
        Option.None => {},
    }
    match spec.gaps {
        Option.Some(v) => flds.push(lib.string_array("gaps", lib.copy_strings(v))),
        Option.None => {},
    }
    lib.node(dup(spec.segment), flds)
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
                conv(Spec {
                        segment: "home",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("landing page: today's catch, opening hours, delivery radius"),
                        entry: Option[str].Some("src/pages/index.tsx"),
                        api: Option[str].None,
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("today's catch lists the fish the shop actually has in stock"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "catalog",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("browse every fish the shop sells, filterable and sortable"),
                        entry: Option[str].Some("src/pages/catalog.tsx"),
                        api: Option[str].None,
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("an empty filter result shows the empty state, not a blank page"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "filter",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("narrows the catalog by species and by availability"),
                                entry: Option[str].Some("src/components/CatalogFilters.tsx"),
                                api: Option[str].None,
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("choosing salmon drops the URL into the filter and the grid to salmon only"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                            Spec {
                                segment: "sort",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("orders the grid by price per kg or by arrival date"),
                                entry: Option[str].Some("src/components/CatalogSort.tsx"),
                                api: Option[str].None,
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("switching to arrival reorders the first row and writes sort=arrival to the URL"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "product",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("one fish: photos, price per kg, origin, stock badge"),
                        entry: Option[str].Some("src/pages/product/[slug].tsx"),
                        api: Option[str].Some("GET /api/products/:slug"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("an unknown slug returns 404 with the not-found page, not a 500"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "price-by-weight",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("price recalculates as the customer picks a weight"),
                                entry: Option[str].Some("src/components/WeightPicker.tsx"),
                                api: Option[str].None,
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                            Spec {
                                segment: "stock-badge",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("shows sold out or the remaining kilos, from the inventory service"),
                                entry: Option[str].Some("src/components/StockBadge.tsx"),
                                api: Option[str].Some("GET /api/products/:slug/stock"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("a fish with zero stock shows sold out and the add-to-cart button is disabled"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "cart",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("the basket: line items, subtotal, checkout entry"),
                        entry: Option[str].Some("src/pages/cart.tsx"),
                        api: Option[str].Some("GET /api/cart"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("reloading the cart page keeps the same line items"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "line-items",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("change weight or remove a line, subtotal follows"),
                                entry: Option[str].Some("src/components/CartLineItem.tsx"),
                                api: Option[str].Some("PATCH /api/cart/items/:id"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("removing the last line shows the empty cart and disables checkout"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                ],
            },
            lib.Area {
                key: "checkout",
                name: "Checkout",
                nodes: [
                conv(Spec {
                        segment: "address",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("delivery address, validated against the shop's delivery radius"),
                        entry: Option[str].Some("src/pages/checkout/address.tsx"),
                        api: Option[str].None,
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("an out-of-radius postal code is rejected before the customer reaches payment"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "slot",
                        status: Option[str].Some("wip"),
                        does: Option[str].Some("pick a delivery window from what the van can actually carry"),
                        entry: Option[str].Some("src/pages/checkout/slot.tsx"),
                        api: Option[str].None,
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("a full window is greyed out; the next available one is preselected"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].Some(["capacity numbers are hard-coded in the UI today"]),
                    }),
                conv(Spec {
                        segment: "payment",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("card payment, or cash on delivery for local orders"),
                        entry: Option[str].Some("src/server.ts"),
                        api: Option[str].Some("POST /api/checkout"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("a declined card keeps the cart intact and shows the decline reason"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "payment-intent",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("server creates the intent, returns the client secret, never the card data"),
                                entry: Option[str].Some("src/server.ts"),
                                api: Option[str].Some("POST /api/payments/intent"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("the response carries a client secret and no card fields"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                            Spec {
                                segment: "webhook",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("payment provider callback flips the order to paid and triggers fulfilment"),
                                entry: Option[str].Some("src/server.ts"),
                                api: Option[str].Some("POST /api/webhooks/payment"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("a replayed webhook is idempotent: the order stays paid and no second email goes out"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                ],
            },
            lib.Area {
                key: "account",
                name: "Account",
                nodes: [
                conv(Spec {
                        segment: "login",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("email plus one-time code, no password to remember"),
                        entry: Option[str].Some("src/pages/login.tsx"),
                        api: Option[str].Some("POST /api/auth/login"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("an expired code is rejected with a message that says so"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "orders",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("order history with the delivery status of each order"),
                        entry: Option[str].Some("src/pages/orders.tsx"),
                        api: Option[str].Some("GET /api/orders"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("a signed-out visitor is redirected to login instead of seeing an empty list"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "reorder",
                                status: Option[str].Some("live"),
                                does: Option[str].Some("puts a past order's lines back in the cart, at today's prices"),
                                entry: Option[str].Some("src/server.ts"),
                                api: Option[str].Some("POST /api/orders/:id/reorder"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("reordering an item that is now sold out drops that line and says which one"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                ],
            },
            lib.Area {
                key: "admin",
                name: "Admin",
                nodes: [
                conv(Spec {
                        segment: "inventory",
                        status: Option[str].Some("staff"),
                        does: Option[str].Some("what came off the boat today, and what is left on the ice"),
                        entry: Option[str].Some("src/pages/admin/inventory.tsx"),
                        api: Option[str].None,
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("a non-staff account gets 403 and the staff nav is absent"),
                        children: Option[Vec[Spec]].Some([
                            Spec {
                                segment: "catch-entry",
                                status: Option[str].Some("staff"),
                                does: Option[str].Some("records a new delivery: species, kilos, landed price"),
                                entry: Option[str].Some("src/server.ts"),
                                api: Option[str].Some("POST /api/admin/catch"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("a saved catch shows up in the storefront within one refresh"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                            Spec {
                                segment: "price-update",
                                status: Option[str].Some("staff"),
                                does: Option[str].Some("changes the per-kg price for a species"),
                                entry: Option[str].Some("src/server.ts"),
                                api: Option[str].Some("PATCH /api/admin/prices/:species"),
                                fields: Option[StrVec].None,
                                expect: Option[str].Some("the new price is on the product page and the cart keeps the price it quoted"),
                                children: Option[Vec[Spec]].None,
                                gaps: Option[StrVec].None,
                            },
                        ]),
                        gaps: Option[StrVec].None,
                    }),
                conv(Spec {
                        segment: "order-queue",
                        status: Option[str].Some("staff"),
                        does: Option[str].Some("the packing list: paid orders waiting to go out today"),
                        entry: Option[str].Some("src/pages/admin/orders.tsx"),
                        api: Option[str].Some("GET /api/admin/orders?status=paid"),
                        fields: Option[StrVec].None,
                        expect: Option[str].Some("marking an order packed removes it from the queue and notifies the customer"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].None,
                    }),
                ],
            },
            lib.Area {
                key: "data",
                name: "Data",
                nodes: [
                conv(Spec {
                        segment: "schema",
                        status: Option[str].Some("live"),
                        does: Option[str].Some("the tables behind the shop"),
                        entry: Option[str].Some("db/schema.sql"),
                        api: Option[str].None,
                        fields: Option[StrVec].Some(["fish", "stock", "orders", "order_items", "customers"]),
                        expect: Option[str].Some("order_items rows keep the price at the time of sale, not a foreign key to today's price"),
                        children: Option[Vec[Spec]].None,
                        gaps: Option[StrVec].None,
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
