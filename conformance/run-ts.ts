import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { flatten } from "../packages/ts/src/dsl.ts";
import { check, drift } from "../packages/ts/src/gates.ts";
import { fromCanonical } from "../packages/ts/src/json.ts";

const here = dirname(fileURLToPath(import.meta.url));
const fixturesDir = join(here, "fixtures");
const emptyRepo = join(fixturesDir, "empty.repo");

interface ExpectedRow {
	key: string;
	area: string;
	depth: number;
	parent: string;
}

interface Expected {
	keys: string[];
	flatten: ExpectedRow[];
	check: string[];
	drift: string[];
}

const sorted = (items: string[]): string[] => [...items].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
const same = (a: unknown, b: unknown): boolean => JSON.stringify(a) === JSON.stringify(b);
const diff = (label: string, actual: unknown, expected: unknown): string =>
	`${label}\n  expected: ${JSON.stringify(expected)}\n  actual:   ${JSON.stringify(actual)}`;

const fixtures = readdirSync(fixturesDir)
	.filter((name) => name.endsWith(".json") && !name.endsWith(".expected.json"))
	.sort();
if (fixtures.length === 0) {
	console.error("no conformance fixtures found in " + fixturesDir);
	process.exit(1);
}

let failed = 0;
for (const file of fixtures) {
	const name = file.replace(/\.json$/, "");
	const inputPath = join(fixturesDir, file);
	const expectedPath = join(fixturesDir, `${name}.expected.json`);
	const failures: string[] = [];
	const loaded = fromCanonical(JSON.parse(readFileSync(inputPath, "utf8")));
	const expected = JSON.parse(readFileSync(expectedPath, "utf8")) as Expected;

	const rows = flatten(loaded.map).map((r) => ({
		key: r.key,
		area: r.area,
		depth: r.depth,
		parent: r.parent ?? "",
	}));
	const keys = [...new Set(rows.map((r) => r.key))].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
	const known = new Set(loaded.statuses);
	const problems = sorted(check(loaded.map, { isStatus: (v: string): v is string => known.has(v) }));
	const repo = existsSync(join(fixturesDir, `${name}.repo`)) ? join(fixturesDir, `${name}.repo`) : emptyRepo;
	const driftProblems = sorted(drift(loaded.map, repo));

	if (!same(rows, expected.flatten)) failures.push(diff("flatten", rows, expected.flatten));
	if (!same(keys, expected.keys)) failures.push(diff("keys", keys, expected.keys));
	if (!same(problems, expected.check)) failures.push(diff("check", problems, expected.check));
	if (!same(driftProblems, expected.drift)) failures.push(diff("drift", driftProblems, expected.drift));

	if (failures.length) {
		failed++;
		console.error(`FAIL ${name}`);
		for (const f of failures) console.error("  " + f.replace(/\n/g, "\n  "));
	} else {
		console.log(`ok ${name} (rows=${rows.length}, keys=${keys.length}, check=${problems.length}, drift=${driftProblems.length})`);
	}
}

if (failed) {
	console.error(`${failed}/${fixtures.length} fixture(s) failed`);
	process.exit(1);
}
console.log(`ok: ${fixtures.length} TS Tier1 fixtures match expected (sorted problems, keys set)`);
