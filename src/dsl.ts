export interface FilePtr {
	readonly file: string;
	readonly symbol?: string;
}

export interface ApiRef {
	readonly method?: string;
	readonly path: string;
}

export type Pointer = string | FilePtr;
export type ApiPointer = string | ApiRef;

export function pointerText(p: Pointer | ApiPointer | undefined): string | undefined {
	if (p === undefined) return undefined;
	if (typeof p === "string") return p;
	if ("file" in p) return p.symbol ? `${p.file}#${p.symbol}` : p.file;
	return p.method ? `${p.method} ${p.path}` : p.path;
}

// Empty is the no-extension default: explicitly no extra fields, not a loose bag.
export type Empty = Record<never, never>;

// Extended<T, X> is the single extension combinator: T with X's fields intersected in.
export type Extended<T, X = Empty> = T & X;

export interface CoreDef<S extends string> {
	status: S;
	does: string;
	at?: string;
	expect?: string;
	ui?: Pointer;
	api?: ApiPointer;
	fields?: readonly string[];
	verify?: readonly string[];
	dependsOn?: readonly string[];
	kind?: string;
	see?: readonly string[];
	gaps?: readonly string[];
}

// One parameter carries everything repo-specific: F is your fields type, status
// included (status: "live" | "stub"). Def<F> intersects F over the core shape
// keyed by F's own status union, plus children that follow the same F.
// No F (the default) means core fields only — the v0.1 shape.
export interface NodeFields {
	status: string;
}

export type Def<F extends NodeFields = CoreDef<string>> = Extended<CoreDef<F["status"]>, F> & {
	readonly children?: Nodes<F>;
};

export interface Nodes<F extends NodeFields = CoreDef<string>> {
	readonly [segment: string]: Def<F>;
}

export interface Area<F extends NodeFields = CoreDef<string>> {
	readonly name: string;
	readonly nodes: Nodes<F>;
}

export type FeatureMap<F extends NodeFields = CoreDef<string>> = {
	readonly [area: string]: Area<F>;
};

export type FieldKind = "file" | "symbol" | "api" | "route" | "list" | "text";

export interface FieldMeta {
	// Render label; omitted means the field name itself.
	readonly label?: string;
	readonly kind: FieldKind;
	readonly drift?: "exists" | "rg" | "none";
	readonly required?: boolean;
}

// A profile is data, not a preset: gates read it to validate and drift-check the
// extra fields a repo chose. Templates in examples/ are copy-and-adapt starting
// points; nothing forces a repo to use any of them.
export type Profile = Readonly<Record<string, FieldMeta>>;

type Nodeish = { readonly [segment: string]: object };
type Areaish = { readonly name: string; readonly nodes: Nodeish };
type Mapish = { readonly [area: string]: Areaish };

export function makeDsl<F extends NodeFields = CoreDef<string>>(
	statuses: readonly F["status"][] = [],
	profile?: Profile,
) {
	const known = new Set<string>(statuses);
	const area = <const N extends string, const T extends Nodes<F>>(name: N, nodes: T) => ({
		name,
		nodes,
	});
	const feature = <const D extends Def<F>>(node: D): D => node;
	const defineMap = <const T extends FeatureMap<F>>(m: T): T => m;
	const isStatus = (value: string): value is F["status"] => known.has(value);
	return { statuses, profile, area, feature, defineMap, isStatus };
}

type Join<P extends string, K extends string> = P extends "" ? K : `${P}-${K}`;

export type KeyPaths<T extends Nodeish, P extends string = ""> = {
	[K in keyof T & string]:
		| Join<P, K>
		| (T[K] extends { children: infer C extends Nodeish } ? KeyPaths<C, Join<P, K>> : never);
}[keyof T & string];

export type MapKeys<T extends Mapish> = {
	[K in keyof T & string]: KeyPaths<T[K]["nodes"], K>;
}[keyof T & string];

export interface Flat<S extends string = string> {
	readonly key: string;
	readonly area: string;
	readonly depth: number;
	readonly def: Def<CoreDef<S>>;
	readonly parent?: string;
}

export function flatten<S extends string = string>(m: FeatureMap<CoreDef<S>>): Flat<S>[] {
	const out: Flat<S>[] = [];
	const walk = (
		nodes: Nodes<CoreDef<S>>,
		path: string[],
		areaKey: string,
		parent: string | undefined,
	): void => {
		for (const segment of Object.keys(nodes)) {
			const def = nodes[segment] as Def<CoreDef<S>>;
			const key = [...path, segment].join("-");
			out.push({ key, area: areaKey, depth: path.length, def, parent });
			if (def.children) walk(def.children, [...path, segment], areaKey, key);
		}
	};
	for (const areaKey of Object.keys(m)) {
		walk((m[areaKey] as Area<CoreDef<S>>).nodes, [areaKey], areaKey, areaKey);
	}
	return out;
}
