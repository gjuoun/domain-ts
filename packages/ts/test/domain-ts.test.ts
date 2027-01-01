import { expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { flatten, makeDsl, type MapKeys } from "../src/dsl.ts";
import { check, drift, nodeBlock, query, render, search } from "../src/gates.ts";
import { init } from "../src/init.ts";
import { type ComponentDef, type ComponentFields } from "../examples/component-library.ts";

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
	expect(check(widgetMap, { isStatus: isWidgetStatus })).toEqual([]);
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

test("drift: entry files resolve in a temp repo", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const MAX_CONCURRENCY = 4;\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(drift(m, dir)).toEqual([]);
});

test("drift: a missing entry file goes red", () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-drift-"));
	mkdirSync(join(dir, "src"), { recursive: true });
	writeFileSync(join(dir, "src/http.ts"), "export const x = 1;\n");
	const { area, feature, defineMap } = makeDsl(["live"] as const);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/gone.ts",
				expect: "a bad payload is rejected",
			}),
		}),
	});
	expect(drift(m, dir)).toEqual(["missing entry file: gateway-http-api -> src/gone.ts"]);
});

test("render: entry, dependsOn and expect are all visible", () => {
	const { area, feature, defineMap } = makeDsl(["live"] as const);
	const m = defineMap({
		gateway: area("Gateway", {
			"http-api": feature({
				status: "live",
				does: "accepts jobs over HTTP",
				entry: "src/http.ts",
				expect: "a bad payload is rejected",
			}),
			"serve-cmd": feature({
				status: "live",
				does: "starts the gateway",
				entry: "src/cli.ts",
				dependsOn: ["gateway-http-api"],
				expect: "serve answers GET /health",
			}),
		}),
	});
	const md = render(m, {});
	expect(md).toContain("entry: src/http.ts");
	expect(md).toContain("dependsOn: gateway-http-api");
	expect(md).toContain("expect: a bad payload is rejected");

	const widgetMd = render(widgetMap, {});
	expect(widgetMd).toContain("entry: src/Button.tsx#Button");
	for (const r of flatten(widgetMap)) expect(widgetMd).toContain(r.key);
});

test("render: every field is printed, not only the core three", () => {
	const md = render(widgetMap, { live: "可用" });
	expect(md).toContain("## controls — Controls");
	expect(md).toContain("[可用]");
	expect(md).toContain("does: the primary action button");
	expect(md).toContain("look: type-scale");
	expect(md).toContain("  - states:\n    - event: hover · state: hovered");
	expect(md).toContain("  - checks:\n    - file: test/button.test.ts · assertion: pressed shows the filled background");
});

test("search: partial keys and field text resolve, and ancestors come along", () => {
	expect(query(widgetMap, "controls-button-icon")?.key).toBe("controls-button-icon");
	expect(search(widgetMap, "button-icon").map((r) => r.key)).toEqual(["controls-button-icon"]);
	expect(search(widgetMap, "icon slot").map((r) => r.key)).toEqual(["controls-button-icon"]);
	expect(search(widgetMap, "controls").map((r) => r.key)).toEqual([
		"controls-button",
		"controls-button-icon",
	]);
	expect(search(widgetMap, "no such thing")).toEqual([]);
	const hit = search(widgetMap, "icon slot")[0]!;
	expect(hit.ancestors).toEqual(["controls", "controls-button"]);
});

test("nodeBlock: a queried parent lists its child keys", () => {
	const hit = query(widgetMap, "controls-button")!;
	const block = nodeBlock(hit, {});
	expect(block).toContain("- `controls-button` [live]");
	expect(block).toContain("- does: the primary action button");
	expect(block).toContain("- children: controls-button-icon");
});

test("cli: --version / --help answer without a map, and a missing map is a clean error", () => {
	const cli = join(import.meta.dir, "..", "src", "cli.ts");
	const pkg = JSON.parse(readFileSync(join(import.meta.dir, "..", "package.json"), "utf8")) as {
		version: string;
	};
	const version = Bun.spawnSync(["bun", "run", cli, "--version"]);
	expect(version.exitCode).toBe(0);
	expect(version.stdout.toString().trim()).toBe(pkg.version);
	const help = Bun.spawnSync(["bun", "run", cli, "--help"]);
	expect(help.exitCode).toBe(0);
	expect(help.stdout.toString()).toContain("usage: domain-ts");
	const missing = Bun.spawnSync([
		"bun",
		"run",
		cli,
		"render",
		"--map",
		join(tmpdir(), "domain-ts-no-such-map.ts"),
	]);
	expect(missing.exitCode).toBe(1);
	expect(missing.stderr.toString()).toContain("map not found");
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
