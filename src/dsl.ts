export interface Def<S extends string = string> {
	status: S;
	does: string;
	at?: string;
	expect?: string;
	ui?: unknown;
	api?: unknown;
	fields?: readonly string[];
	see?: readonly string[];
	gaps?: readonly string[];
	children?: Nodes<S>;
}

export interface Nodes<S extends string = string> {
	readonly [segment: string]: Def<S>;
}

export interface Area<S extends string = string> {
	readonly name: string;
	readonly nodes: Nodes<S>;
}

export type FeatureMap<S extends string = string> = { readonly [area: string]: Area<S> };

type Nodeish = { readonly [segment: string]: object };
type Areaish = { readonly name: string; readonly nodes: Nodeish };
type Mapish = { readonly [area: string]: Areaish };

export function makeDsl<S extends string>(statuses: readonly S[]) {
	const known = new Set<string>(statuses);
	const area = <const N extends string, const T extends Nodes<S>>(name: N, nodes: T) => ({ name, nodes });
	const feature = <const T extends Def<S>>(d: T): T => d;
	const defineMap = <const T extends FeatureMap<S>>(m: T): T => m;
	const isStatus = (value: string): value is S => known.has(value);
	return { statuses, area, feature, defineMap, isStatus };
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
	readonly def: Def<S>;
	readonly parent?: string;
}

export function flatten<S extends string>(m: FeatureMap<S>): Flat<S>[] {
	const out: Flat<S>[] = [];
	const walk = (nodes: Nodes<S>, path: string[], areaKey: string, parent: string | undefined): void => {
		for (const segment of Object.keys(nodes)) {
			const def = nodes[segment] as Def<S>;
			const key = [...path, segment].join("-");
			out.push({ key, area: areaKey, depth: path.length, def, parent });
			if (def.children) walk(def.children, [...path, segment], areaKey, key);
		}
	};
	for (const areaKey of Object.keys(m)) {
		walk((m[areaKey] as Area<S>).nodes, [areaKey], areaKey, areaKey);
	}
	return out;
}