import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import {
	flatten,
	pointerText,
	type CoreDef,
	type FeatureMap,
	type FieldMeta,
	type Flat,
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
	m: FeatureMap<CoreDef<S>>,
	gates: Gates<S>,
): string[] {
	const rows = flatten(m);
	const problems: string[] = [];
	const keys = new Set<string>();
	for (const r of rows) {
		if (keys.has(r.key)) problems.push(`duplicate key: ${r.key}`);
		keys.add(r.key);
		if (!gates.isStatus(r.def.status)) problems.push(`illegal status: ${r.key} = ${r.def.status}`);
		if (r.def.does.trim().length < 4) problems.push(`empty does: ${r.key}`);
		if (!r.def.expect) problems.push(`missing expect: ${r.key}`);
		const hasProfileField = profileList(gates.profile).some(
			([name]) => !isEmpty(fieldOf(r.def, name)),
		);
		if (!r.def.ui && !r.def.api && !r.def.at && !hasProfileField)
			problems.push(`no pointer: ${r.key}`);
		for (const [name, meta] of profileList(gates.profile)) {
			const v = fieldOf(r.def, name);
			if (meta.required && isEmpty(v)) problems.push(`missing ${name}: ${r.key}`);
			if (meta.kind === "list" && v !== undefined && !Array.isArray(v))
				problems.push(`${name} not a list: ${r.key}`);
		}
	}
	if (rows.length === 0) problems.push("empty map: no nodes");
	for (const r of rows) {
		for (const s of r.def.see ?? []) if (!keys.has(s)) problems.push(`dangling see: ${r.key} -> ${s}`);
		for (const s of r.def.dependsOn ?? [])
			if (!keys.has(s)) problems.push(`dangling dependsOn: ${r.key} -> ${s}`);
	}
	return problems;
}

function rgHit(needle: string, root: string): boolean {
	const hit = spawnSync("rg", ["-q", "-F", needle, root], { stdio: "ignore" });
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

export function drift<S extends string>(
	m: FeatureMap<CoreDef<S>>,
	repo: string,
	profile?: Profile,
): string[] {
	const root = repo.replace(/^~(?=\/|$)/, homedir());
	const out: string[] = [];
	const exists = (key: string, what: string, file: string) => {
		if (!existsSync(join(root, file))) out.push(`missing ${what}: ${key} -> ${file}`);
	};
	for (const r of flatten(m)) {
		const uiFile = typeof r.def.ui === "object" ? r.def.ui?.file : r.def.ui;
		if (typeof uiFile === "string") exists(r.key, "ui file", uiFile);
		const apiText =
			typeof r.def.api === "string" ? r.def.api : r.def.api?.path;
		if (typeof apiText === "string" && !rgHit(apiText, root))
			out.push(`api not found in repo: ${r.key} -> ${apiText}`);
		// fields stays descriptive notation (protocol names, table names);
		// repos that want symbol-level drift declare it via PROFILE (kind: "symbol").
		for (const f of r.def.verify ?? []) exists(r.key, "verify file", f);
		for (const [name, meta] of profileList(profile)) {
			const v = fieldOf(r.def, name);
			if (v === undefined || meta.drift === "none" || !meta.drift) continue;
			for (const item of asList(v)) {
				if (meta.drift === "exists") {
					const f = fileOf(item);
					if (f) exists(r.key, `${name} file`, f);
				} else if (typeof item === "string" && !rgHit(item, root)) {
					out.push(`${name} not found in repo: ${r.key} -> ${item}`);
				}
			}
		}
	}
	return out;
}

export function render<S extends string>(
	m: FeatureMap<CoreDef<S>>,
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
		lines.push(`${pad}  - does: ${def.does}`);
		if (def.kind) lines.push(`${pad}  - kind: ${def.kind}`);
		if (def.at) lines.push(`${pad}  - at: ${def.at}`);
		const ui = pointerText(def.ui);
		if (ui) lines.push(`${pad}  - ui: ${ui}`);
		const api = pointerText(def.api);
		if (api) lines.push(`${pad}  - api: ${api}`);
		if (def.fields) lines.push(`${pad}  - fields: ${def.fields.join(" · ")}`);
		for (const [name, meta] of profileList(profile)) {
			const v = fieldOf(def, name);
			if (v === undefined) continue;
			const text = Array.isArray(v)
				? v.map((i) => (typeof i === "string" ? i : JSON.stringify(i))).join(" · ")
				: String(v);
			lines.push(`${pad}  - ${meta.label ?? name}: ${text}`);
		}
		if (def.verify) lines.push(`${pad}  - verify: ${def.verify.join(" · ")}`);
		if (def.dependsOn) lines.push(`${pad}  - dependsOn: ${def.dependsOn.join(" · ")}`);
		if (def.see) lines.push(`${pad}  - see: ${def.see.join(" · ")}`);
		if (def.gaps) lines.push(`${pad}  - gaps: ${def.gaps.join(" · ")}`);
		lines.push(`${pad}  - expect: ${def.expect}`);
	}
	return lines.join("\n");
}

export function query<S extends string>(
	m: FeatureMap<CoreDef<S>>,
	key: string,
): (Flat<S> & { ancestors: string[] }) | null {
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
