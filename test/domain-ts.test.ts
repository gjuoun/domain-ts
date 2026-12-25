import { expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { flatten, makeDsl, type MapKeys } from "../src/dsl.ts";
import { check, drift, query, render } from "../src/gates.ts";
import { init } from "../src/init.ts";
import { LABELS, map } from "../examples/super-web.ts";
import { LABELS as SHOP_LABELS, map as shop } from "../examples/fish-shop.ts";
import { PROFILE as BACKEND_PROFILE, map as backend } from "../examples/backend-service.ts";
import {
	type ComponentDef,
	PROFILE as COMPONENT_PROFILE,
	map as components,
} from "../examples/component-library.ts";

const REPO = "~/code/gjuoun/super-web";
const { isStatus } = makeDsl([...new Set(flatten(map).map((r) => r.def.status))]);
const { isStatus: isShopStatus } = makeDsl([...new Set(flatten(shop).map((r) => r.def.status))]);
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

test("backend-service template: passes check with its PROFILE", () => {
	const { isStatus } = makeDsl(["live", "wip"]);
	expect(check(backend, { isStatus, profile: BACKEND_PROFILE })).toEqual([]);
});

test("component-library template: passes check with its PROFILE", () => {
	const { isStatus } = makeDsl(["live", "stub"]);
	expect(check(components, { isStatus, profile: COMPONENT_PROFILE })).toEqual([]);
});

test("profile: a missing required field fails check", () => {
	const { area, feature, defineMap, isStatus } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const bad = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				api: "/v1/jobs",
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(check(bad, { isStatus, profile: BACKEND_PROFILE })).toContain("missing entry: gateway-http-api");
});

test("check: a dangling dependsOn fails like a dangling see", () => {
	const { area, feature, defineMap, isStatus } = makeDsl(["live"] as const);
	const bad = defineMap({
		main: area("Main", {
			home: feature({
				status: "live",
				does: "the landing node",
				at: "/",
				dependsOn: ["main-ghost"],
				expect: "the page renders",
			}),
		}),
	});
	expect(check(bad, { isStatus })).toContain("dangling dependsOn: main-home -> main-ghost");
});

test("drift: object pointers, fields, verify and profile files resolve in a temp repo", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	mkdirSync(join(dir, "test"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const MAX_CONCURRENCY = 4; // GET /v1/jobs\n");
	writeFileSync(join(dir, "test/http.test.ts"), "// http tests\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				api: { method: "POST", path: "/v1/jobs" },
				config: ["MAX_CONCURRENCY"],
				fields: ["MAX_CONCURRENCY"],
				verify: ["test/http.test.ts"],
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(drift(m, dir, BACKEND_PROFILE)).toEqual([]);
});

test("drift: a missing verify file and a stale profile symbol go red", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const x = 1;\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				config: ["RENAMED_AWAY"],
				verify: ["test/gone.test.ts"],
				expect: "a bad payload is rejected",
			}),
		}),
	});
	const out = drift(m, dir, BACKEND_PROFILE);
	expect(out).toContain("missing verify file: gateway-http-api -> test/gone.test.ts");
	expect(out).toContain("config not found in repo: gateway-http-api -> RENAMED_AWAY");
});

test("render: ui, api, verify, dependsOn and profile fields are all visible", () => {
	const md = render(components, {}, COMPONENT_PROFILE);
	expect(md).toContain("ui: src/components/Button.tsx#Button");
	expect(md).toContain("look: type-scale");
	const md2 = render(backend, {}, BACKEND_PROFILE);
	expect(md2).toContain("api: POST /v1/jobs");
	expect(md2).toContain("verify: test/http.test.ts");
	expect(md2).toContain("dependsOn: gateway-http-api");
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

test("contract: Def<F> (single param) requires the repo fields, children included", () => {
	const ok: ComponentDef = {
		status: "live",
		does: "a button with an icon slot",
		look: [],
		states: [],
		checks: [],
		children: { c: { status: "stub", does: "the icon", look: [], states: [], checks: [] } },
	};
	// @ts-expect-error — missing look/states/checks
	const bad: ComponentDef = { status: "live", does: "a button without its fields" };
	const badChild: ComponentDef = {
		status: "live",
		does: "a button whose child lacks fields",
		look: [],
		states: [],
		checks: [],
		children: {
			// @ts-expect-error — child missing look/states/checks
			c: { status: "stub", does: "the icon" },
		},
	};
	expect(ok.status).toBe("live");
	void bad;
	void badChild;
});

test("contract: the key union is computed at type level", () => {
	const keys: MapKeys<typeof map>[] = ["session-ws-protocol"];
	// @ts-expect-error — not a key in this map
	keys.push("session-ws-nope");
	expect(keys).toHaveLength(2);
});