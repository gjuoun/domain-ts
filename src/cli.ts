#!/usr/bin/env node
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { flatten, makeDsl, type FeatureMap, type Flat } from "./dsl.ts";
import { check, drift, nodeBlock, query, render, search, type Hit } from "./gates.ts";
import { init } from "./init.ts";

const argv = process.argv.slice(2);

const VALUE_FLAGS = new Set(["--map", "--repo", "--statuses", "--status"]);
const flags: Record<string, string> = {};
const positional: string[] = [];
for (let i = 0; i < argv.length; i++) {
	const a = argv[i]!;
	if (VALUE_FLAGS.has(a)) {
		const v = argv[++i];
		if (v !== undefined) flags[a] = v;
	} else if (a.startsWith("--")) {
		flags[a] = "true";
	} else {
		positional.push(a);
	}
}

const sub = positional[0] ?? "render";
const terms = positional.slice(1);

const mapPath = resolve(flags["--map"] ?? "docs/features/map.ts");
const repoPath = flags["--repo"] ?? ".";
const statuses = flags["--statuses"] ?? "";
const json = flags["--json"] === "true";

if (sub === "init") {
	const result = await init(repoPath, argv.includes("--force"));
	if (!result.created) {
		console.error(`already exists: ${result.mapPath} (pass --force to overwrite)`);
		process.exit(1);
	}
	console.log(`created: ${result.mapPath}`);
	if (result.scriptsAdded.length) console.log(`package.json scripts added: ${result.scriptsAdded.join(", ")}`);
	console.log("next: write the first node, then run features:check — it fails until the map is real");
	process.exit(0);
}

type MapModule = {
	map: FeatureMap;
	LABELS?: Record<string, string>;
	STATUSES?: readonly string[];
};

const mod = (await import(pathToFileURL(mapPath).href)) as MapModule;
if (!mod.map) {
	console.error(`no \`map\` export in ${mapPath}`);
	process.exit(1);
}

const vocabulary = statuses
	? (statuses.split(",").map((s) => s.trim()) as string[])
	: (mod.STATUSES ?? [...new Set(flatten(mod.map).map((r) => r.def.status))]);
const { isStatus } = makeDsl(vocabulary as string[]);

const labels = mod.LABELS ?? {};

const oneLine = (s: string, max = 120): string => {
	const flat = s.replace(/\s+/g, " ").trim();
	return flat.length > max ? `${flat.slice(0, max - 1)}…` : flat;
};

const summary = (r: Flat): string => {
	const def = r.def as unknown as Record<string, unknown>;
	const status = String(def.status ?? "");
	const text = typeof def.does === "string" ? def.does : typeof def.expect === "string" ? def.expect : "";
	return `${r.key} [${labels[status] ?? status}]${text ? ` — ${oneLine(text)}` : ""}`;
};

if (sub === "render") {
	console.log(render(mod.map, labels));
} else if (sub === "check") {
	const problems = check(mod.map, { isStatus });
	if (problems.length) {
		for (const p of problems) console.error(`problem: ${p}`);
		process.exit(1);
	}
	console.log(`ok: ${flatten(mod.map).length} nodes, ${Object.keys(mod.map).length} areas`);
} else if (sub === "drift") {
	const problems = drift(mod.map, repoPath);
	if (problems.length) {
		for (const p of problems) console.error(`drift: ${p}`);
		process.exit(1);
	}
	console.log(`ok: every pointer still resolves in ${repoPath}`);
} else if (sub === "query" || sub === "list") {
	const statusFilter = flags["--status"];
	const rows = flatten(mod.map).filter((r) => !statusFilter || r.def.status === statusFilter);
	if (sub === "list" || terms.length === 0) {
		if (json) console.log(JSON.stringify(rows.map((r) => query(mod.map, r.key)), null, 2));
		else console.log(rows.map(summary).join("\n"));
		process.exit(0);
	}
	let code = 0;
	const chunks: string[] = [];
	for (const term of terms) {
		const exact = query(mod.map, term);
		const hits: Hit[] = exact ? [exact] : search(mod.map, term);
		if (hits.length === 0) {
			console.error(`not found: ${term}`);
			code = 1;
			continue;
		}
		if (json) {
			chunks.push(JSON.stringify(hits.length === 1 ? hits[0] : hits, null, 2));
		} else if (hits.length === 1) {
			chunks.push(nodeBlock(hits[0]!, labels));
		} else {
			chunks.push([`${hits.length} matches for "${term}":`, ...hits.map(summary)].join("\n"));
		}
	}
	if (chunks.length) console.log(chunks.join("\n\n"));
	process.exit(code);
} else {
	console.error(`unknown subcommand: ${sub} (init | render | check | drift | query | list)`);
	process.exit(1);
}
