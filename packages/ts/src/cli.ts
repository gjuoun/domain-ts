#!/usr/bin/env node
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { flatten, makeDsl, type FeatureMap, type Flat } from "./dsl.ts";
import { check, drift, nodeBlock, query, render, search, type Hit } from "./gates.ts";
import { init } from "./init.ts";
import { parseCanonical, stringifyCanonical, toCanonical } from "./json.ts";

const argv = process.argv.slice(2);

const USAGE = `domain-ts — feature map as a typed domain language

usage: domain-ts <command> [--map docs/features/map.ts] [--repo .]

commands:
  render              print the generated markdown view (every field)
  check               structure gate: status, entry, expect, dangling dependsOn
  drift               pointer gate: every entry file exists
  export              print the canonical JSON form of a map (--out <path> writes it)
  query <term...>     exact key → node block; otherwise search key + field text
                      (--json for the structured hit; no term → list every key)
  list                every key: key [status] — does (--status <s> filters)
  init                write docs/features/map.ts + package scripts

options:
  --map <path>        map module (default docs/features/map.ts)
  --repo <path>       repo root for drift (default .)
  --statuses <a,b>    status vocabulary override
  --json              structured output for query / list
  --out <path>        write export output to a file instead of stdout
  --version, -v       print the package version
  --help, -h          print this help
`;

if (argv.includes("--help") || argv.includes("-h") || argv[0] === "help") {
	console.log(USAGE);
	process.exit(0);
}
if (argv.includes("--version") || argv.includes("-v")) {
	const pkg = fileURLToPath(new URL("../package.json", import.meta.url));
	console.log(JSON.parse(readFileSync(pkg, "utf8")).version);
	process.exit(0);
}

const VALUE_FLAGS = new Set(["--map", "--repo", "--statuses", "--status", "--out"]);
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

if (!existsSync(mapPath)) {
	console.error(`map not found: ${mapPath}`);
	console.error("run \`domain-ts init\` here, or pass --map <path>");
	process.exit(1);
}

type MapModule = {
	map: FeatureMap;
	LABELS?: Record<string, string>;
	STATUSES?: readonly string[];
};

let mod: MapModule;
if (mapPath.endsWith(".json")) {
	try {
		const loaded = parseCanonical(readFileSync(mapPath, "utf8"));
		mod = { map: loaded.map, LABELS: loaded.labels, STATUSES: loaded.statuses };
	} catch (err) {
		console.error(`invalid canonical map: ${mapPath}: ${err instanceof Error ? err.message : String(err)}`);
		process.exit(1);
	}
} else {
	mod = (await import(pathToFileURL(mapPath).href)) as MapModule;
}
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

if (sub === "export") {
	const doc = toCanonical(mod.map, { labels, statuses: vocabulary });
	const out = stringifyCanonical(doc);
	const outPath = flags["--out"];
	if (outPath) {
		writeFileSync(resolve(outPath), out);
		console.log(`wrote: ${outPath}`);
	} else {
		process.stdout.write(out);
	}
	process.exit(0);
} else if (sub === "render") {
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
	console.error(`unknown subcommand: ${sub} (init | render | check | drift | export | query | list)`);
	process.exit(1);
}
