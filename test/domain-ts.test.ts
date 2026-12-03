import { expect, test } from "bun:test";
import { existsSync, mkdtempSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { flatten, makeDsl, type MapKeys } from "../src/dsl.ts";
import { check, drift, query, render } from "../src/gates.ts";
import { init } from "../src/init.ts";
import { LABELS, map, REPO } from "../examples/super-web.ts";

const { isStatus } = makeDsl(["live", "stub", "debug"] as const);
const root = REPO.replace(/^~(?=\/|$)/, homedir());

test("example map passes its own gates", () => {
	expect(check(map, { isStatus })).toEqual([]);
});

test("keys are derived from nesting and unique", () => {
	const keys = flatten(map).map((r) => r.key);
	expect(new Set(keys).size).toBe(keys.length);
	expect(keys).toContain("shell-tab-bar-close");
	expect(keys).toContain("session-ws-protocol");
});

test("query returns the ancestor chain", () => {
	expect(query(map, "shell-tab-bar-close")?.ancestors).toEqual(["shell", "shell-tab-bar"]);
});

test("render emits every key", () => {
	const md = render(map, LABELS);
	for (const r of flatten(map)) expect(md).toContain(r.key);
});

test("an empty map fails instead of passing silently", () => {
	expect(check({} as Record<string, never>, { isStatus })).toEqual(["empty map: no nodes"]);
});

test.skipIf(!existsSync(root))("drift: pointers still resolve in the repo", () => {
	expect(drift(map, REPO)).toEqual([]);
});

test("init writes the template once and refuses to overwrite", async () => {
	const dir = mkdtempSync(join(tmpdir(), "domain-ts-"));
	const first = await init(dir);
	expect(first.created).toBe(true);
	expect(existsSync(join(dir, "docs/features/map.ts"))).toBe(true);
	const second = await init(dir);
	expect(second.created).toBe(false);
});

test("contract: the key union is computed at type level", () => {
	const keys: MapKeys<typeof map>[] = ["session-ws-protocol"];
	// @ts-expect-error — not a key in this map
	keys.push("session-ws-nope");
	expect(keys).toHaveLength(2);
});