import { expect, test } from "bun:test";
import { existsSync, mkdtempSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { flatten, makeDsl, type MapKeys } from "../src/dsl.ts";
import { check, drift, query, render } from "../src/gates.ts";
import { init } from "../src/init.ts";
import { LABELS, map, REPO, STATUSES } from "../examples/super-web.ts";
import { LABELS as SHOP_LABELS, map as shop, STATUSES as SHOP_STATUSES } from "../examples/fish-shop.ts";

const { isStatus } = makeDsl(STATUSES);
const { isStatus: isShopStatus } = makeDsl(SHOP_STATUSES);
const root = REPO.replace(/^~(?=\/|$)/, homedir());

test("super-web: passes its own gates", () => {
	expect(check(map, { isStatus })).toEqual([]);
});

test("super-web: keys are derived from nesting and unique", () => {
	const keys = flatten(map).map((r) => r.key);
	expect(new Set(keys).size).toBe(keys.length);
	expect(keys).toContain("shell-tab-bar-close");
	expect(keys).toContain("session-ws-protocol");
});

test("super-web: query returns the ancestor chain", () => {
	expect(query(map, "shell-tab-bar-close")?.ancestors).toEqual(["shell", "shell-tab-bar"]);
});

test("super-web: render emits every key", () => {
	const md = render(map, LABELS);
	for (const r of flatten(map)) expect(md).toContain(r.key);
});

test.skipIf(!existsSync(root))("super-web: drift, pointers still resolve in the repo", () => {
	expect(drift(map, REPO)).toEqual([]);
});

test("fish-shop: passes the structure gate", () => {
	expect(check(shop, { isStatus: isShopStatus })).toEqual([]);
});

test("fish-shop: frontend and backend nodes share one tree", () => {
	const keys = flatten(shop).map((r) => r.key);
	expect(keys).toContain("storefront-product-price-by-weight");
	expect(keys).toContain("checkout-payment-payment-intent");
	expect(keys).toContain("admin-inventory-catch-entry");
	expect(query(shop, "storefront-catalog-filter")?.ancestors).toEqual(["storefront", "storefront-catalog"]);
});

test("fish-shop: every node carries an observable expectation", () => {
	const missing = flatten(shop).filter((r) => !r.def.expect).map((r) => r.key);
	expect(missing).toEqual([]);
});

test("fish-shop: render is stable and mentions each status label", () => {
	const md = render(shop, SHOP_LABELS);
	expect(md).toContain("staff only");
	expect(md).toContain("in progress");
});

test("an empty map fails instead of passing silently", () => {
	expect(check({} as Record<string, never>, { isStatus })).toEqual(["empty map: no nodes"]);
});

test("init writes the template once and refuses to overwrite", async () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-"));
	expect((await init(dir)).created).toBe(true);
	expect(existsSync(join(dir, "docs/features/map.ts"))).toBe(true);
	expect((await init(dir)).created).toBe(false);
});

test("contract: the key union is computed at type level", () => {
	const keys: MapKeys<typeof map>[] = ["session-ws-protocol"];
	// @ts-expect-error — not a key in this map
	keys.push("session-ws-nope");
	expect(keys).toHaveLength(2);
});