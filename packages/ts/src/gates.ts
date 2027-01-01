import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import {
	flatten,
	pointerText,
	type Area,
	type FeatureMap,
	type Flat,
	type NodeFields,
	type Pointer,
} from "./dsl.ts";

export interface Gates<S extends string> {
	isStatus: (value: string) => value is S;
}

const isEmpty = (v: unknown): boolean =>
	v === undefined || v === null || v === "" || (Array.isArray(v) && v.length === 0);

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
	}
	if (rows.length === 0) problems.push("empty map: no nodes");
	for (const r of rows) {
		for (const s of r.def.dependsOn ?? [])
			if (!keys.has(s)) problems.push(`dangling dependsOn: ${r.key} -> ${s}`);
	}
	return problems;
}

function fileOf(value: unknown): string | undefined {
	if (typeof value === "string") return value;
	if (value !== null && typeof value === "object" && "file" in value) {
		const f = (value as { file: unknown }).file;
		return typeof f === "string" ? f : undefined;
	}
	return undefined;
}

export function drift(m: FeatureMap<NodeFields>, repo: string): string[] {
	const root = repo.replace(/^~(?=\/|$)/, homedir());
	const out: string[] = [];
	const exists = (key: string, what: string, file: string) => {
		if (!existsSync(join(root, file))) out.push(`missing ${what}: ${key} -> ${file}`);
	};
	for (const r of flatten(m)) {
		const entryFile = fileOf(r.def.entry);
		if (entryFile) exists(r.key, "entry file", entryFile);
	}
	return out;
}

// One-line form of any field value: strings as-is, arrays joined with " · ",
// objects as "key: value" pairs. Array-of-object fields get sub-bullets below.
function inlineValue(v: unknown): string {
	if (v === null) return "null";
	if (typeof v === "string") return v;
	if (typeof v === "number" || typeof v === "boolean") return String(v);
	if (Array.isArray(v)) return v.map(inlineValue).join(" · ");
	if (typeof v === "object") {
		const entries = Object.entries(v as Record<string, unknown>).filter(([, x]) => x !== undefined);
		return entries.map(([k, x]) => `${k}: ${inlineValue(x)}`).join(" · ");
	}
	return String(v);
}

function fieldLines(name: string, value: unknown, indent: string): string[] {
	const pad = `${indent}  `;
	const isObject = (x: unknown): boolean => x !== null && typeof x === "object";
	if (Array.isArray(value) && value.some(isObject)) {
		return [`${pad}- ${name}:`, ...value.map((item) => `${pad}  - ${inlineValue(item)}`)];
	}
	const [first, ...rest] = inlineValue(value).split("\n");
	const lines = [`${pad}- ${name}: ${first}`];
	for (const line of rest) lines.push(`${pad}  ${line}`);
	return lines;
}

function nodeLines(
	r: Flat,
	labels: Record<string, string>,
	indent: string,
	withChildren: boolean,
): string[] {
	const def = r.def as unknown as Record<string, unknown>;
	const status = String(def.status ?? "");
	const lines = [`${indent}- \`${r.key}\` [${labels[status] ?? status}]`];
	for (const [name, value] of Object.entries(def)) {
		if (name === "status" || name === "children" || value === undefined) continue;
		if (name === "entry") {
			const entry = pointerText(value as Pointer);
			if (entry) lines.push(`${indent}  - entry: ${entry}`);
			continue;
		}
		lines.push(...fieldLines(name, value, indent));
	}
	if (withChildren && def.children && typeof def.children === "object") {
		const kids = Object.keys(def.children as Record<string, unknown>).map((s) => `${r.key}-${s}`);
		if (kids.length) lines.push(`${indent}  - children: ${kids.join(" · ")}`);
	}
	return lines;
}

export function render(m: FeatureMap<NodeFields>, labels: Record<string, string>): string {
	const lines: string[] = ["# feature map (generated — do not edit)", ""];
	let area = "";
	for (const r of flatten(m)) {
		if (r.area !== area) {
			area = r.area;
			const name = (m[area] as Area<NodeFields>).name;
			if (lines[lines.length - 1] !== "") lines.push("");
			lines.push(name && name !== area ? `## ${area} — ${name}` : `## ${area}`, "");
		}
		const indent = "  ".repeat(Math.max(0, r.depth - 1));
		lines.push(...nodeLines(r, labels, indent, false));
	}
	return lines.join("\n");
}

export interface Hit extends Flat {
	readonly ancestors: string[];
}

function withAncestors(rows: Flat[], hit: Flat): Hit {
	const ancestors: string[] = [];
	let parent = hit.parent;
	while (parent) {
		ancestors.unshift(parent);
		parent = rows.find((r) => r.key === parent)?.parent;
	}
	return { ...hit, ancestors };
}

export function query(m: FeatureMap<NodeFields>, key: string): Hit | null {
	const rows = flatten(m);
	const hit = rows.find((r) => r.key === key);
	return hit ? withAncestors(rows, hit) : null;
}

// Substring search over key + every field value; whitespace-separated tokens all
// have to match (AND). Exact keys are the caller's job (query) — this is the fallback.
export function search(m: FeatureMap<NodeFields>, term: string): Hit[] {
	const rows = flatten(m);
	const tokens = term.toLowerCase().split(/\s+/).filter(Boolean);
	if (!tokens.length) return [];
	const haystack = (r: Flat): string => {
		const { children: _children, ...rest } = r.def as unknown as Record<string, unknown>;
		return `${r.key} ${JSON.stringify(rest)}`.toLowerCase();
	};
	return rows
		.filter((r) => {
			const text = haystack(r);
			return tokens.every((t) => text.includes(t));
		})
		.map((r) => withAncestors(rows, r));
}

export function nodeBlock(r: Flat, labels: Record<string, string>): string {
	return nodeLines(r, labels, "", true).join("\n");
}
