import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { flatten, pointerText, type FeatureMap, type Flat, type NodeFields } from "./dsl.ts";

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

export function render(m: FeatureMap<NodeFields>, labels: Record<string, string>): string {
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
