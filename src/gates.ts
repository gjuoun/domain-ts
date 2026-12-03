import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { flatten, type FeatureMap, type Flat } from "./dsl.ts";

export interface Gates<S extends string> {
	isStatus: (value: string) => value is S;
}

export function check<S extends string>(m: FeatureMap<S>, gates: Gates<S>): string[] {
	const rows = flatten(m);
	const problems: string[] = [];
	const keys = new Set<string>();
	for (const r of rows) {
		if (keys.has(r.key)) problems.push(`duplicate key: ${r.key}`);
		keys.add(r.key);
		if (!gates.isStatus(r.def.status)) problems.push(`illegal status: ${r.key} = ${r.def.status}`);
		if (r.def.does.trim().length < 4) problems.push(`empty does: ${r.key}`);
		if (!r.def.expect) problems.push(`missing expect: ${r.key}`);
		if (!r.def.ui && !r.def.api && !r.def.at) problems.push(`no pointer: ${r.key}`);
	}
	if (rows.length === 0) problems.push("empty map: no nodes");
	for (const r of rows) {
		for (const s of r.def.see ?? []) if (!keys.has(s)) problems.push(`dangling see: ${r.key} -> ${s}`);
	}
	return problems;
}

export function drift<S extends string>(m: FeatureMap<S>, repo: string): string[] {
	const root = repo.replace(/^~(?=\/|$)/, homedir());
	const out: string[] = [];
	for (const r of flatten(m)) {
		const ui = r.def.ui;
		if (typeof ui === "string" && !existsSync(join(root, ui))) out.push(`missing ui file: ${r.key} -> ${ui}`);
		const api = r.def.api;
		if (typeof api === "string") {
			const hit = spawnSync("rg", ["-q", "-F", api, root], { stdio: "ignore" });
			if (hit.status !== 0) out.push(`api not found in repo: ${r.key} -> ${api}`);
		}
	}
	return out;
}

export function render<S extends string>(m: FeatureMap<S>, labels: Record<string, string>): string {
	const lines: string[] = ["# feature map (generated — do not edit)", ""];
	let area = "";
	for (const r of flatten(m)) {
		if (r.area !== area) {
			area = r.area;
			lines.push(`## ${area}`, "");
		}
		const pad = "  ".repeat(Math.max(0, r.depth - 1));
		lines.push(`${pad}- \`${r.key}\` [${labels[r.def.status] ?? r.def.status}]`);
		lines.push(`${pad}  - does: ${r.def.does}`);
		if (r.def.at) lines.push(`${pad}  - at: ${r.def.at}`);
		if (r.def.fields) lines.push(`${pad}  - fields: ${r.def.fields.join(" · ")}`);
		lines.push(`${pad}  - expect: ${r.def.expect}`);
	}
	return lines.join("\n");
}

export function query<S extends string>(m: FeatureMap<S>, key: string): (Flat<S> & { ancestors: string[] }) | null {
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