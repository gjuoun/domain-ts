export interface InitResult {
    mapPath: string;
    created: boolean;
    scriptsAdded: string[];
}
export declare function init(repo: string, force?: boolean): Promise<InitResult>;
