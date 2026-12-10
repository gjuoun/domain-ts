import { type FeatureMap, type Flat } from "./dsl.ts";
export interface Gates<S extends string> {
    isStatus: (value: string) => value is S;
}
export declare function check<S extends string>(m: FeatureMap<S>, gates: Gates<S>): string[];
export declare function drift<S extends string>(m: FeatureMap<S>, repo: string): string[];
export declare function render<S extends string>(m: FeatureMap<S>, labels: Record<string, string>): string;
export declare function query<S extends string>(m: FeatureMap<S>, key: string): (Flat<S> & {
    ancestors: string[];
}) | null;
