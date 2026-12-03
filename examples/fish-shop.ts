import { makeDsl } from "../src/dsl.ts";

export const STATUSES = ["live", "wip", "staff"] as const;

export const LABELS: Record<(typeof STATUSES)[number], string> = {
	live: "public",
	wip: "in progress",
	staff: "staff only",
};

const { area, feature, defineMap } = makeDsl(STATUSES);

export const map = defineMap({
	storefront: area("Storefront", {
		home: feature({
			status: "live",
			does: "landing page: today's catch, opening hours, delivery radius",
			ui: "src/pages/index.tsx",
			at: "/",
			expect: "today's catch lists the fish the shop actually has in stock",
		}),
		catalog: feature({
			status: "live",
			does: "browse every fish the shop sells, filterable and sortable",
			ui: "src/pages/catalog.tsx",
			at: "/catalog",
			expect: "an empty filter result shows the empty state, not a blank page",
			children: {
				filter: feature({
					status: "live",
					does: "narrows the catalog by species and by availability",
					ui: "src/components/CatalogFilters.tsx",
					at: "/catalog?species=salmon",
					expect: "choosing salmon drops the URL into the filter and the grid to salmon only",
				}),
				sort: feature({
					status: "live",
					does: "orders the grid by price per kg or by arrival date",
					ui: "src/components/CatalogSort.tsx",
					expect: "switching to arrival reorders the first row and writes sort=arrival to the URL",
				}),
			},
		}),
		product: feature({
			status: "live",
			does: "one fish: photos, price per kg, origin, stock badge",
			ui: "src/pages/product/[slug].tsx",
			api: "GET /api/products/:slug",
			at: "/fish/:slug",
			expect: "an unknown slug returns 404 with the not-found page, not a 500",
			children: {
				"price-by-weight": feature({
					status: "live",
					does: "price recalculates as the customer picks a weight",
					ui: "src/components/WeightPicker.tsx",
					expect: "picking 1.5 kg shows the total as 1.5 times the per-kg price, rounded to cents",
				}),
				"stock-badge": feature({
					status: "live",
					does: "shows sold out or the remaining kilos, from the inventory service",
					api: "GET /api/products/:slug/stock",
					expect: "a fish with zero stock shows sold out and the add-to-cart button is disabled",
				}),
			},
		}),
		cart: feature({
			status: "live",
			does: "the basket: line items, subtotal, checkout entry",
			ui: "src/pages/cart.tsx",
			api: "GET /api/cart",
			at: "/cart",
			expect: "reloading the cart page keeps the same line items",
			children: {
				"line-items": feature({
					status: "live",
					does: "change weight or remove a line, subtotal follows",
					api: "PATCH /api/cart/items/:id",
					expect: "removing the last line shows the empty cart and disables checkout",
				}),
			},
		}),
	}),
	checkout: area("Checkout", {
		address: feature({
			status: "live",
			does: "delivery address, validated against the shop's delivery radius",
			ui: "src/pages/checkout/address.tsx",
			expect: "an out-of-radius postal code is rejected before the customer reaches payment",
		}),
		slot: feature({
			status: "wip",
			does: "pick a delivery window from what the van can actually carry",
			ui: "src/pages/checkout/slot.tsx",
			expect: "a full window is greyed out; the next available one is preselected",
			gaps: ["capacity numbers are hard-coded in the UI today"],
		}),
		payment: feature({
			status: "live",
			does: "card payment, or cash on delivery for local orders",
			api: "POST /api/checkout",
			expect: "a declined card keeps the cart intact and shows the decline reason",
			children: {
				"payment-intent": feature({
					status: "live",
					does: "server creates the intent, returns the client secret, never the card data",
					api: "POST /api/payments/intent",
					expect: "the response carries a client secret and no card fields",
				}),
				webhook: feature({
					status: "live",
					does: "payment provider callback flips the order to paid and triggers fulfilment",
					api: "POST /api/webhooks/payment",
					expect: "a replayed webhook is idempotent: the order stays paid and no second email goes out",
				}),
			},
		}),
	}),
	account: area("Account", {
		login: feature({
			status: "live",
			does: "email plus one-time code, no password to remember",
			ui: "src/pages/login.tsx",
			api: "POST /api/auth/login",
			expect: "an expired code is rejected with a message that says so",
		}),
		orders: feature({
			status: "live",
			does: "order history with the delivery status of each order",
			ui: "src/pages/orders.tsx",
			api: "GET /api/orders",
			expect: "a signed-out visitor is redirected to login instead of seeing an empty list",
			children: {
				reorder: feature({
					status: "live",
					does: "puts a past order's lines back in the cart, at today's prices",
					api: "POST /api/orders/:id/reorder",
					expect: "reordering an item that is now sold out drops that line and says which one",
				}),
			},
		}),
	}),
	admin: area("Admin", {
		inventory: feature({
			status: "staff",
			does: "what came off the boat today, and what is left on the ice",
			ui: "src/pages/admin/inventory.tsx",
			at: "/admin/inventory",
			expect: "a non-staff account gets 403 and the staff nav is absent",
			children: {
				"catch-entry": feature({
					status: "staff",
					does: "records a new delivery: species, kilos, landed price",
					api: "POST /api/admin/catch",
					expect: "a saved catch shows up in the storefront within one refresh",
				}),
				"price-update": feature({
					status: "staff",
					does: "changes the per-kg price for a species",
					api: "PATCH /api/admin/prices/:species",
					expect: "the new price is on the product page and the cart keeps the price it quoted",
				}),
			},
		}),
		"order-queue": feature({
			status: "staff",
			does: "the packing list: paid orders waiting to go out today",
			ui: "src/pages/admin/orders.tsx",
			api: "GET /api/admin/orders?status=paid",
			expect: "marking an order packed removes it from the queue and notifies the customer",
		}),
	}),
	data: area("Data", {
		schema: feature({
			status: "live",
			does: "the tables behind the shop",
			at: "db/schema.sql",
			fields: ["fish", "stock", "orders", "order_items", "customers"],
			expect: "order_items rows keep the price at the time of sale, not a foreign key to today's price",
		}),
	}),
});