import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import {
	flatten,
	pointerText,
	type FeatureMap,
	type FieldMeta,
	type Flat,
	type NodeFields,
	type Pointer,
	type Profile,
} from "./dsl.ts";

export interface Gates<S extends string> {
	isStatus: (value: string) => value is S;
	profile?: Profile;
}

const fieldOf = (def: object, name: string): unknown =>
	(def as Record<string, unknown>)[name];

const isEmpty = (v: unknown): boolean =>
	v === undefined || v === null || v === "" || (Array.isArray(v) && v.length === 0);

const asList = (v: unknown): unknown[] => (Array.isArray(v) ? v : [v]);

function profileList(profile: Profile | undefined): [string, FieldMeta][] {
	return profile ? Object.entries(profile) : [];
}

export function check<S extends string>(
	m: FeatureMap<NodeFields>,
	gates: Gates<S>,
): string[] {
	const rows = flatten(m);
	const problems: string[] = [];
	const keys = new Set<string>();
	for (const r of rows) {
		if (keys.has(r.key)) problems.push(`duplicate key: ${r.key}`);
		keys.add(r.key);
		if (!gates.isStatus(r.def.status)) problems.push(`illegal status: ${r.key} = ${r.def.status}`);
		if (isEmpty(r.def.entry)) problems.push(`missing entry: ${r.key}`);
		if (!r.def.expect) problems.push(`missing expect: ${r.key}`);
		for (const [name, meta] of profileList(gates.profile)) {
			const v = fieldOf(r.def, name);
			if (meta.required && isEmpty(v)) problems.push(`missing ${name}: ${r.key}`);
			if (meta.kind === "list" && v !== undefined && !Array.isArray(v))
				problems.push(`${name} not a list: ${r.key}`);
		}
	}
	if (rows.length === 0) problems.push("empty map: no nodes");
	for (const r of rows) {
		for (const s of r.def.dependsOn ?? [])
			if (!keys.has(s)) problems.push(`dangling dependsOn: ${r.key} -> ${s}`);
	}
	return problems;
}

const SKIP_DIRS = new Set(["node_modules", ".git", "dist"]);

// Pure-JS fallback for machines without ripgrep installed (CI runners, fresh
// laptops): same "does this text appear anywhere in the repo" question.
function scanHit(needle: string, dir: string): boolean {
	let entries;
	try {
		entries = readdirSync(dir, { withFileTypes: true });
	} catch {
		return false;
	}
	for (const e of entries) {
		if (SKIP_DIRS.has(e.name)) continue;
		const p = join(dir, e.name);
		if (e.isDirectory()) {
			if (scanHit(needle, p)) return true;
		} else if (e.isFile()) {
			try {
				if (readFileSync(p, "utf8").includes(needle)) return true;
			} catch {
				// unreadable or binary file — skip
			}
		}
	}
	return false;
}

function rgHit(needle: string, root: string): boolean {
	const hit = spawnSync("rg", ["-q", "-F", needle, root], { stdio: "ignore" });
	if (hit.error || hit.status === null || hit.status > 1) return scanHit(needle, root);
	return hit.status === 0;
}

function fileOf(value: unknown): string | undefined {
	if (typeof value === "string") return value;
	if (value !== null && typeof value === "object" && "file" in value) {
		const f = (value as { file: unknown }).file;
		return typeof f === "string" ? f : undefined;
	}
	return undefined;
}

const rgNeedle = (item: unknown): string | undefined => {
	if (typeof item === "string") return item;
	if (item !== null && typeof item === "object" && "path" in item) {
		const p = (item as { path: unknown }).path;
		return typeof p === "string" ? p : undefined;
	}
	return pointerText(item as Pointer);
};

export function drift(
	m: FeatureMap<NodeFields>,
	repo: string,
	profile?: Profile,
): string[] {
	const root = repo.replace(/^~(?=\/|$)/, homedir());
	const out: string[] = [];
	const exists = (key: string, what: string, file: string) => {
		if (!existsSync(join(root, file))) out.push(`missing ${what}: ${key} -> ${file}`);
	};
	for (const r of flatten(m)) {
		const entryFile = fileOf(r.def.entry);
		if (entryFile) exists(r.key, "entry file", entryFile);
		for (const [name, meta] of profileList(profile)) {
			const v = fieldOf(r.def, name);
			if (v === undefined || meta.drift === "none" || !meta.drift) continue;
			for (const item of asList(v)) {
				if (meta.drift === "exists") {
					const f = fileOf(item);
					if (f) exists(r.key, `${name} file`, f);
				} else {
					const needle = rgNeedle(item);
					if (needle && !rgHit(needle, root))
						out.push(`${name} not found in repo: ${r.key} -> ${needle}`);
				}
			}
		}
	}
	return out;
}

export function render(
	m: FeatureMap<NodeFields>,
	labels: Record<string, string>,
	profile?: Profile,
): string {
	const lines: string[] = ["# feature map (generated — do not edit)", ""];
	let area = "";
	for (const r of flatten(m)) {
		if (r.area !== area) {
			area = r.area;
			lines.push(`## ${area}`, "");
		}
		const pad = "  ".repeat(Math.max(0, r.depth - 1));
		const def = r.def;
		lines.push(`${pad}- \`${r.key}\` [${labels[def.status] ?? def.status}]`);
		const entry = pointerText(def.entry);
		if (entry) lines.push(`${pad}  - entry: ${entry}`);
		for (const [name, meta] of profileList(profile)) {
			const v = fieldOf(def, name);
			if (v === undefined) continue;
			const text = Array.isArray(v)
				? v.map((i) => (typeof i === "string" ? i : JSON.stringify(i))).join(" · ")
				: String(v);
			lines.push(`${pad}  - ${meta.label ?? name}: ${text}`);
		}
		if (def.dependsOn) lines.push(`${pad}  - dependsOn: ${def.dependsOn.join(" · ")}`);
		lines.push(`${pad}  - expect: ${def.expect}`);
	}
	return lines.join("\n");
}

export function query(
	m: FeatureMap<NodeFields>,
	key: string,
): (Flat & { ancestors: string[] }) | null {
	const rows = flatten(m);
	const hit = rows.find((r) => r.key === key);
	if (!hit) return null;
	const ancestors: string[] = [];
	let parent = hit.parent;
	while (parent) {
		ancestors.unshift(parent);
		parent = rows.find((r) => r.key === parent)?.parent;
	}
	return { ...hit, ancestors };
}
