import { expect, test } from "bun:test";
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { flatten } from "../src/dsl.ts";
import { check, drift, render } from "../src/gates.ts";
import {
	checkJson,
	driftJson,
	fromCanonical,
	parseCanonical,
	stringifyCanonical,
	toCanonical,
} from "../src/json.ts";
import { map as fishShop } from "../examples/fish-shop.ts";
import { map as superWeb } from "../examples/super-web.ts";
import { map as backend } from "../examples/backend-service.ts";
import { map as components } from "../examples/component-library.ts";

const examples = [
	{ name: "fish-shop", map: fishShop, statuses: ["live", "wip", "staff"] },
	{ name: "super-web", map: superWeb, statuses: ["live", "debug"] },
	{ name: "backend-service", map: backend, statuses: ["live", "wip"] },
	{ name: "component-library", map: components, statuses: ["live", "stub"] },
] as const;

test("json: every example map round-trips through canonical JSON with identical gate results", () => {
	for (const example of examples) {
		const labels = { live: "可用", wip: "进行中", stub: "占位" };
		const canonical = toCanonical(example.map as never, { labels, statuses: example.statuses });
		const text = stringifyCanonical(canonical);
		const doc = JSON.parse(text) as unknown;
		const loaded = fromCanonical(doc);
		const parsed = parseCanonical(text);

		expect(parsed.labels).toEqual(labels);
		expect(loaded.statuses).toEqual([...example.statuses]);
		expect(canonical.version).toBe(1);

		const statusSet = new Set<string>(example.statuses);
		const isStatus = (value: string): value is string => statusSet.has(value);

		expect(flatten(loaded.map).map((r) => r.key)).toEqual(
			flatten(example.map as never).map((r) => r.key),
		);
		expect(flatten(loaded.map).map((r) => [r.key, r.area, r.depth, r.parent])).toEqual(
			flatten(example.map as never).map((r) => [r.key, r.area, r.depth, r.parent]),
		);
		expect(checkJson(doc, example.statuses)).toEqual(
			check(example.map as never, { isStatus }),
		);

		const dir = mkdtempSync(join(tmpdir(), "domain-ts-json-"));
		mkdirSync(join(dir, "src"), { recursive: true });
		writeFileSync(join(dir, "src/server.ts"), "export const x = 1;\n");
		const nativeDrift = drift(example.map as never, dir);
		expect(driftJson(doc, dir)).toEqual(nativeDrift);
		expect(loaded.labels).toEqual(labels);
		expect(render(loaded.map as never, labels)).toBe(render(example.map as never, labels));
	}
});

test("json: empty and invalid canonical documents report the specified problems and errors", () => {
	const empty = { version: 1, map: {}, statuses: ["live"] };
	expect(checkJson(empty)).toEqual(["empty map: no nodes"]);
	expect(driftJson(empty, tmpdir())).toEqual([]);
	expect(() => fromCanonical({ version: 2, map: {} })).toThrow("unsupported version");
	expect(() => fromCanonical({ version: 1, map: [] })).toThrow("map must be an object");
});

test("json: cli export emits canonical JSON that the cli check and render accept", () => {
	const pkgRoot = join(import.meta.dir, "..");
	const cli = join(pkgRoot, "src", "cli.ts");
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-export-"));
	const jsonPath = join(dir, "fish-shop.json");

	const exported = Bun.spawnSync([
		"bun",
		"run",
		cli,
		"export",
		"--map",
		"examples/fish-shop.ts",
		"--out",
		jsonPath,
	], { cwd: pkgRoot });
	expect(exported.exitCode).toBe(0);

	const doc = JSON.parse(readFileSync(jsonPath, "utf8")) as {
		version: number;
		map: Record<string, { name: string; nodes: Record<string, unknown> }>;
		statuses: string[];
	};
	expect(doc.version).toBe(1);
	expect(Object.keys(doc.map)).toEqual(["storefront", "checkout", "account", "admin", "data"]);
	expect(doc.statuses).toEqual(["live", "wip", "staff"]);

	const checked = Bun.spawnSync(["bun", "run", cli, "check", "--map", jsonPath], { cwd: pkgRoot });
	expect(checked.exitCode).toBe(0);
	expect(checked.stdout.toString()).toContain("ok:");

	const nativeRender = Bun.spawnSync(["bun", "run", cli, "render", "--map", "examples/fish-shop.ts"], {
		cwd: pkgRoot,
	});
	const jsonRender = Bun.spawnSync(["bun", "run", cli, "render", "--map", jsonPath], {
		cwd: pkgRoot,
	});
	expect(jsonRender.exitCode).toBe(0);
	expect(jsonRender.stdout.toString()).toBe(nativeRender.stdout.toString());

	const typedMap = fishShop as never as Parameters<typeof flatten>[0];
	expect(flatten(typedMap).length).toBeGreaterThan(0);
});
