import { expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { flatten, makeDsl, type MapKeys, type Profile } from "../src/dsl.ts";
import { check, drift, query, render } from "../src/gates.ts";
import { init } from "../src/init.ts";
import { type ComponentDef, type ComponentFields } from "../examples/component-library.ts";

const BACKEND_PROFILE: Profile = {
	cmd: { kind: "text", required: true },
	config: { kind: "symbol", drift: "rg" },
	test: { kind: "list", drift: "exists" },
};

const COMPONENT_PROFILE: Profile = {
	look: { kind: "list", required: true },
	states: { kind: "list", required: true },
	checks: { kind: "list", required: true },
};

const { isStatus } = makeDsl(["live", "wip", "stub"]);

const widget = makeDsl<ComponentFields>();
const widgetMap = widget.defineMap({
	controls: widget.area("Controls", {
		button: widget.feature({
			status: "live",
			does: "the primary action button",
			entry: { file: "src/Button.tsx", symbol: "Button" },
			look: ["type-scale"],
			states: [{ event: "hover", state: "hovered" }],
			checks: [{ file: "test/button.test.ts", assertion: "pressed shows the filled background" }],
			expect: "a disabled button does not fire click",
			children: {
				icon: widget.feature({
					status: "stub",
					does: "leading icon slot",
					entry: { file: "src/Button.tsx", symbol: "ButtonIcon" },
					look: ["icon-align"],
					states: [{ event: "icon set", state: "aligned" }],
					checks: [{ file: "test/button.test.ts", assertion: "icon and label share one baseline" }],
					expect: "with no icon the label stays centered",
				}),
			},
		}),
	}),
});

test("query returns the ancestor chain", () => {
	expect(query(widgetMap, "controls-button-icon")?.ancestors).toEqual(["controls", "controls-button"]);
});

test("check: a valid map passes and an empty map fails instead of passing silently", () => {
	const { isStatus: isWidgetStatus } = makeDsl(["live", "stub"]);
	expect(check(widgetMap, { isStatus: isWidgetStatus, profile: COMPONENT_PROFILE })).toEqual([]);
	expect(check({} as Record<string, never>, { isStatus })).toEqual(["empty map: no nodes"]);
});

test("check: a node without an entry fails", () => {
	const { area, feature, defineMap, isStatus } = makeDsl(["live"] as const);
	const bad = defineMap({
		main: area("Main", {
			home: feature({
				status: "live",
				does: "the landing node",
				expect: "the page renders",
			}),
		}),
	});
	expect(check(bad, { isStatus })).toEqual(["missing entry: main-home"]);
});

test("profile: a missing required field fails check", () => {
	const { area, feature, defineMap, isStatus } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const bad = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(check(bad, { isStatus, profile: BACKEND_PROFILE })).toContain("missing cmd: gateway-http-api");
});

test("check: a dangling dependsOn fails", () => {
	const { area, feature, defineMap, isStatus } = makeDsl(["live"] as const);
	const bad = defineMap({
		main: area("Main", {
			home: feature({
				status: "live",
				does: "the landing node",
				entry: "src/home.tsx",
				dependsOn: ["main-ghost"],
				expect: "the page renders",
			}),
		}),
	});
	expect(check(bad, { isStatus })).toContain("dangling dependsOn: main-home -> main-ghost");
});

test("drift: entry, test files and profile symbols resolve in a temp repo", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	mkdirSync(join(dir, "test"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const MAX_CONCURRENCY = 4;\n");
	writeFileSync(join(dir, "test/http.test.ts"), "// http tests\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				cmd: "serve",
				config: ["MAX_CONCURRENCY"],
				test: ["test/http.test.ts"],
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(drift(m, dir, BACKEND_PROFILE)).toEqual([]);
});

test("drift: a missing entry file, test file and stale symbol go red", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const x = 1;\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/gone.ts",
				cmd: "serve",
				config: ["RENAMED_AWAY"],
				test: ["test/gone.test.ts"],
				expect: "a bad payload is rejected",
			}),
		}),
	});
	const out = drift(m, dir, BACKEND_PROFILE);
	expect(out).toContain("missing entry file: gateway-http-api -> src/gone.ts");
	expect(out).toContain("missing test file: gateway-http-api -> test/gone.test.ts");
	expect(out).toContain("config not found in repo: gateway-http-api -> RENAMED_AWAY");
});

test("render: entry, dependsOn, expect and profile fields are all visible", () => {
	const { area, feature, defineMap } = makeDsl(["live"] as const, BACKEND_PROFILE);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				cmd: "serve",
				expect: "a bad payload is rejected",
			}),
			"serve-cmd": feature({
				status: "live",
				does: "starts the gateway",
				entry: "src/cli.ts",
				cmd: "serve",
				dependsOn: ["gateway-http-api"],
				expect: "serve answers GET /health",
			}),
		}),
	});
	const md = render(m, {}, BACKEND_PROFILE);
	expect(md).toContain("entry: src/http.ts");
	expect(md).toContain("cmd: serve");
	expect(md).toContain("dependsOn: gateway-http-api");

	const widgetMd = render(widgetMap, {}, COMPONENT_PROFILE);
	expect(widgetMd).toContain("entry: src/Button.tsx#Button");
	expect(widgetMd).toContain("look: type-scale");
	expect(widgetMd).toContain('states: {"event":"hover","state":"hovered"}');
	for (const r of flatten(widgetMap)) expect(widgetMd).toContain(r.key);
});

test("init writes the template once and refuses to overwrite", async () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-"));
	expect((await init(dir)).created).toBe(true);
	expect(existsSync(join(dir, "docs/features/map.ts"))).toBe(true);
	expect((await init(dir)).created).toBe(false);
});

test("contract: Def<F> (single param) requires the repo fields, children included", () => {
	type WidgetDef = ComponentDef;
	const ok: WidgetDef = {
		status: "live",
		does: "a button with an icon slot",
		look: [],
		states: [],
		checks: [],
		children: { c: { status: "stub", does: "the icon", look: [], states: [], checks: [] } },
	};
	// @ts-expect-error — missing look/states/checks
	const bad: WidgetDef = { status: "live", does: "a button without its fields" };
	const badChild: WidgetDef = {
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
	const keys: MapKeys<typeof widgetMap>[] = ["controls-button-icon"];
	// @ts-expect-error — not a key in this map
	keys.push("controls-button-nope");
	expect(keys).toHaveLength(2);
});
