// Candidate 3 — closure block builder on the fish-shop slice.
use lib
use std.io

struct FB {
    pub segment: str,
    pub fields: Vec[lib.Field],
}

impl FB {
    pub fn status(mut self, take value: str) { self.fields.push(lib.status(value)) }
    pub fn does(mut self, take value: str) { self.fields.push(lib.does(value)) }
    pub fn entry(mut self, take value: str) { self.fields.push(lib.entry(value)) }
    pub fn api(mut self, take value: str) { self.fields.push(lib.field("api", value)) }
    pub fn fields(mut self, take items: StrVec) { self.fields.push(lib.string_array("fields", items)) }
    pub fn expect(mut self, take value: str) { self.fields.push(lib.expect(value)) }
    pub fn gaps(mut self, take items: StrVec) { self.fields.push(lib.string_array("gaps", items)) }
    pub fn children(mut self, take kids: Vec[lib.Node]) { self.fields.push(lib.children(kids)) }
    pub fn take_fields(take self) -> Vec[lib.Field] { self.fields }
}

fn feature(take segment: str, configure: fn(mut FB) -> ()) -> lib.Node {
    var b = FB { segment: segment, fields: [] }
    configure(mut b)
    lib.node(segment, b.take_fields())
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
                    feature("home") { f =>
                        f.status("live")
                        f.does("landing page: today's catch, opening hours, delivery radius")
                        f.entry("src/pages/index.tsx")
                        f.expect("today's catch lists the fish the shop actually has in stock")
                    },
                    feature("catalog") { f =>
                        f.status("live")
                        f.does("browse every fish the shop sells, filterable and sortable")
                        f.entry("src/pages/catalog.tsx")
                        f.expect("an empty filter result shows the empty state, not a blank page")
                        f.children([
                            feature("filter") { g =>
                                g.status("live")
                                g.does("narrows the catalog by species and by availability")
                                g.entry("src/components/CatalogFilters.tsx")
                                g.expect("choosing salmon drops the URL into the filter and the grid to salmon only")
                            },
                            feature("sort") { g =>
                                g.status("live")
                                g.does("orders the grid by price per kg or by arrival date")
                                g.entry("src/components/CatalogSort.tsx")
                                g.expect("switching to arrival reorders the first row and writes sort=arrival to the URL")
                            },
                        ])
                    },
                    feature("product") { f =>
                        f.status("live")
                        f.does("one fish: photos, price per kg, origin, stock badge")
                        f.entry("src/pages/product/[slug].tsx")
                        f.api("GET /api/products/:slug")
                        f.expect("an unknown slug returns 404 with the not-found page, not a 500")
                        f.children([
                            feature("price-by-weight") { g =>
                                g.status("live")
                                g.does("price recalculates as the customer picks a weight")
                                g.entry("src/components/WeightPicker.tsx")
                                g.expect("picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents")
                            },
                            feature("stock-badge") { g =>
                                g.status("live")
                                g.does("shows sold out or the remaining kilos, from the inventory service")
                                g.entry("src/components/StockBadge.tsx")
                                g.api("GET /api/products/:slug/stock")
                                g.expect("a fish with zero stock shows sold out and the add-to-cart button is disabled")
                            },
                        ])
                    },
                    feature("cart") { f =>
                        f.status("live")
                        f.does("the basket: line items, subtotal, checkout entry")
                        f.entry("src/pages/cart.tsx")
                        f.api("GET /api/cart")
                        f.expect("reloading the cart page keeps the same line items")
                        f.children([
                            feature("line-items") { g =>
                                g.status("live")
                                g.does("change weight or remove a line, subtotal follows")
                                g.entry("src/components/CartLineItem.tsx")
                                g.api("PATCH /api/cart/items/:id")
                                g.expect("removing the last line shows the empty cart and disables checkout")
                            },
                        ])
                    },
                ],
            },
            lib.Area {
                key: "checkout",
                name: "Checkout",
                nodes: [
                    feature("address") { f =>
                        f.status("live")
                        f.does("delivery address, validated against the shop's delivery radius")
                        f.entry("src/pages/checkout/address.tsx")
                        f.expect("an out-of-radius postal code is rejected before the customer reaches payment")
                    },
                    feature("slot") { f =>
                        f.status("wip")
                        f.does("pick a delivery window from what the van can actually carry")
                        f.entry("src/pages/checkout/slot.tsx")
                        f.expect("a full window is greyed out; the next available one is preselected")
                        f.gaps(["capacity numbers are hard-coded in the UI today"])
                    },
                    feature("payment") { f =>
                        f.status("live")
                        f.does("card payment, or cash on delivery for local orders")
                        f.entry("src/server.ts")
                        f.api("POST /api/checkout")
                        f.expect("a declined card keeps the cart intact and shows the decline reason")
                        f.children([
                            feature("payment-intent") { g =>
                                g.status("live")
                                g.does("server creates the intent, returns the client secret, never the card data")
                                g.entry("src/server.ts")
                                g.api("POST /api/payments/intent")
                                g.expect("the response carries a client secret and no card fields")
                            },
                            feature("webhook") { g =>
                                g.status("live")
                                g.does("payment provider callback flips the order to paid and triggers fulfilment")
                                g.entry("src/server.ts")
                                g.api("POST /api/webhooks/payment")
                                g.expect("a replayed webhook is idempotent: the order stays paid and no second email goes out")
                            },
                        ])
                    },
                ],
            },
            lib.Area {
                key: "account",
                name: "Account",
                nodes: [
                    feature("login") { f =>
                        f.status("live")
                        f.does("email plus one-time code, no password to remember")
                        f.entry("src/pages/login.tsx")
                        f.api("POST /api/auth/login")
                        f.expect("an expired code is rejected with a message that says so")
                    },
                    feature("orders") { f =>
                        f.status("live")
                        f.does("order history with the delivery status of each order")
                        f.entry("src/pages/orders.tsx")
                        f.api("GET /api/orders")
                        f.expect("a signed-out visitor is redirected to login instead of seeing an empty list")
                        f.children([
                            feature("reorder") { g =>
                                g.status("live")
                                g.does("puts a past order's lines back in the cart, at today's prices")
                                g.entry("src/server.ts")
                                g.api("POST /api/orders/:id/reorder")
                                g.expect("reordering an item that is now sold out drops that line and says which one")
                            },
                        ])
                    },
                ],
            },
            lib.Area {
                key: "admin",
                name: "Admin",
                nodes: [
                    feature("inventory") { f =>
                        f.status("staff")
                        f.does("what came off the boat today, and what is left on the ice")
                        f.entry("src/pages/admin/inventory.tsx")
                        f.expect("a non-staff account gets 403 and the staff nav is absent")
                        f.children([
                            feature("catch-entry") { g =>
                                g.status("staff")
                                g.does("records a new delivery: species, kilos, landed price")
                                g.entry("src/server.ts")
                                g.api("POST /api/admin/catch")
                                g.expect("a saved catch shows up in the storefront within one refresh")
                            },
                            feature("price-update") { g =>
                                g.status("staff")
                                g.does("changes the per-kg price for a species")
                                g.entry("src/server.ts")
                                g.api("PATCH /api/admin/prices/:species")
                                g.expect("the new price is on the product page and the cart keeps the price it quoted")
                            },
                        ])
                    },
                    feature("order-queue") { f =>
                        f.status("staff")
                        f.does("the packing list: paid orders waiting to go out today")
                        f.entry("src/pages/admin/orders.tsx")
                        f.api("GET /api/admin/orders?status=paid")
                        f.expect("marking an order packed removes it from the queue and notifies the customer")
                    },
                ],
            },
            lib.Area {
                key: "data",
                name: "Data",
                nodes: [
                    feature("schema") { f =>
                        f.status("live")
                        f.does("the tables behind the shop")
                        f.entry("db/schema.sql")
                        f.fields(["fish", "stock", "orders", "order_items", "customers"])
                        f.expect("order_items rows keep the price at the time of sale, not a foreign key to today's price")
                    },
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
