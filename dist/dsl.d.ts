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
export type FeatureMap<S extends string = string> = {
    readonly [area: string]: Area<S>;
};
type Nodeish = {
    readonly [segment: string]: object;
};
type Areaish = {
    readonly name: string;
    readonly nodes: Nodeish;
};
type Mapish = {
    readonly [area: string]: Areaish;
};
export declare function makeDsl<S extends string>(statuses: readonly S[]): {
    statuses: readonly S[];
    area: <const N extends string, const T extends Nodes<S>>(name: N, nodes: T) => {
        name: N;
        nodes: T;
    };
    feature: <const T extends Def<S>>(d: T) => T;
    defineMap: <const T extends FeatureMap<S>>(m: T) => T;
    isStatus: (value: string) => value is S;
};
type Join<P extends string, K extends string> = P extends "" ? K : `${P}-${K}`;
export type KeyPaths<T extends Nodeish, P extends string = ""> = {
    [K in keyof T & string]: Join<P, K> | (T[K] extends {
        children: infer C extends Nodeish;
    } ? KeyPaths<C, Join<P, K>> : never);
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
export declare function flatten<S extends string>(m: FeatureMap<S>): Flat<S>[];
export {};
