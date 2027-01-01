import { flatten, type Area, type Def, type FeatureMap, type Flat, type NodeFields, type Nodes } from "./dsl.ts";
import { check, drift } from "./gates.ts";

export const CANONICAL_VERSION = 1;

export interface CanonicalArea {
	name: string;
	nodes: Record<string, CanonicalNode>;
}

export interface CanonicalNode {
	status?: string;
	entry?: unknown;
	dependsOn?: readonly string[];
	expect?: unknown;
	children?: Record<string, CanonicalNode>;
	[field: string]: unknown;
}

export interface CanonicalMap {
	version: number;
	map: Record<string, CanonicalArea>;
	labels?: Record<string, string>;
	statuses?: readonly string[];
}

export interface ExportOptions {
	labels?: Record<string, string>;
	statuses?: readonly string[];
}

export interface LoadedCanonical {
	map: FeatureMap<NodeFields>;
	labels: Record<string, string>;
	statuses: string[];
}

function cloneJson(value: unknown): unknown {
	if (Array.isArray(value)) return value.map(cloneJson);
	if (value !== null && typeof value === "object") {
		const out: Record<string, unknown> = {};
		for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
			if (v === undefined) continue;
			out[k] = cloneJson(v);
		}
		return out;
	}
	return value;
}

function toCanonicalNodes(nodes: Nodes<NodeFields>): Record<string, CanonicalNode> {
	const out: Record<string, CanonicalNode> = {};
	for (const segment of Object.keys(nodes)) {
		const def = nodes[segment] as Def<NodeFields> & Record<string, unknown>;
		const node: Record<string, unknown> = {};
		for (const [field, value] of Object.entries(def)) {
			if (value === undefined) continue;
			if (field === "children") {
				if (value && typeof value === "object" && !Array.isArray(value)) {
					node.children = toCanonicalNodes(value as Nodes<NodeFields>);
				}
				continue;
			}
			node[field] = cloneJson(value);
		}
		out[segment] = node as CanonicalNode;
	}
	return out;
}

export function toCanonical(m: FeatureMap<NodeFields>, options: ExportOptions = {}): CanonicalMap {
	const map: Record<string, CanonicalArea> = {};
	for (const areaKey of Object.keys(m)) {
		const area = m[areaKey] as Area<NodeFields>;
		map[areaKey] = {
			name: area.name,
			nodes: toCanonicalNodes(area.nodes),
		};
	}
	const statuses =
		options.statuses !== undefined
			? [...options.statuses]
			: [...new Set(flatten(m).map((r) => r.def.status))];
	const doc: CanonicalMap = {
		version: CANONICAL_VERSION,
		map,
		statuses,
	};
	if (options.labels !== undefined) doc.labels = { ...options.labels };
	return doc;
}

function fromCanonicalNodes(raw: unknown, where: string): Nodes<NodeFields> {
	if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
		throw new Error(`canonical map: ${where} must be an object`);
	}
	const out: Record<string, Def<NodeFields>> = {};
	for (const [segment, value] of Object.entries(raw as Record<string, unknown>)) {
		if (value === null || typeof value !== "object" || Array.isArray(value)) {
			throw new Error(`canonical map: ${where}.${segment} must be an object`);
		}
		const node: Record<string, unknown> = {};
		for (const [field, fieldValue] of Object.entries(value as Record<string, unknown>)) {
			if (field === "children") {
				node.children = fromCanonicalNodes(fieldValue, `${where}.${segment}.children`);
			} else {
				node[field] = cloneJson(fieldValue);
			}
		}
		out[segment] = node as unknown as Def<NodeFields>;
	}
	return out;
}

export function fromCanonical(doc: unknown): LoadedCanonical {
	if (doc === null || typeof doc !== "object" || Array.isArray(doc)) {
		throw new Error("canonical map: document must be an object");
	}
	const raw = doc as Record<string, unknown>;
	if (raw.version !== CANONICAL_VERSION) {
		throw new Error(`canonical map: unsupported version ${String(raw.version)}`);
	}
	if (raw.map === null || typeof raw.map !== "object" || Array.isArray(raw.map)) {
		throw new Error("canonical map: map must be an object");
	}
	const map: Record<string, Area<NodeFields>> = {};
	for (const [areaKey, areaValue] of Object.entries(raw.map as Record<string, unknown>)) {
		if (areaValue === null || typeof areaValue !== "object" || Array.isArray(areaValue)) {
			throw new Error(`canonical map: area ${areaKey} must be an object`);
		}
		const area = areaValue as Record<string, unknown>;
		const name = typeof area.name === "string" ? area.name : areaKey;
		map[areaKey] = { name, nodes: fromCanonicalNodes(area.nodes, `map.${areaKey}.nodes`) };
	}
	const labels: Record<string, string> = {};
	if (raw.labels !== undefined) {
		if (raw.labels === null || typeof raw.labels !== "object" || Array.isArray(raw.labels)) {
			throw new Error("canonical map: labels must be an object");
		}
		for (const [k, v] of Object.entries(raw.labels as Record<string, unknown>)) {
			if (typeof v === "string") labels[k] = v;
		}
	}
	let statuses: string[];
	if (raw.statuses !== undefined) {
		if (!Array.isArray(raw.statuses) || raw.statuses.some((s) => typeof s !== "string")) {
			throw new Error("canonical map: statuses must be an array of strings");
		}
		statuses = [...(raw.statuses as string[])];
	} else {
		statuses = [...new Set(flatten(map).map((r) => r.def.status))];
	}
	return { map, labels, statuses };
}

export function parseCanonical(text: string): LoadedCanonical {
	return fromCanonical(JSON.parse(text));
}

export function stringifyCanonical(doc: CanonicalMap): string {
	return JSON.stringify(doc, null, 2) + "\n";
}

export function flattenJson(doc: unknown): Flat[] {
	return flatten(fromCanonical(doc).map);
}

export function checkJson(doc: unknown, statuses?: readonly string[]): string[] {
	return checkLoaded(fromCanonical(doc), statuses);
}

export function driftJson(doc: unknown, repo: string): string[] {
	return driftLoaded(fromCanonical(doc), repo);
}


function checkLoaded(loaded: LoadedCanonical, statuses?: readonly string[]): string[] {
	const vocab = statuses ?? loaded.statuses;
	const known = new Set<string>(vocab);
	return check(loaded.map, { isStatus: (value: string): value is string => known.has(value) });
}

function driftLoaded(loaded: LoadedCanonical, repo: string): string[] {
	return drift(loaded.map, repo);
}
