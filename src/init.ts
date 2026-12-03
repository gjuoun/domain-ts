import { existsSync, mkdirSync } from "node:fs";
import { readFile, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";

const TEMPLATE = `import { makeDsl } from "@gjuoun/domain-ts";

// 词表按这个 repo 的领域定义，不要通用化。
export const STATUSES = ["live", "stub"] as const;
export type Status = (typeof STATUSES)[number];
export const LABELS: Record<Status, string> = { live: "可用", stub: "占位" };

const { area, feature, defineMap } = makeDsl(STATUSES);

// 指针（ui / api / at）相对这个 repo 的根目录解析。
export const REPO = ".";

export const map = defineMap({
	main: area("Main", {
		// key 由嵌套派生：main-<segment>。段名写 kebab。
		// home: feature({
		//   status: "live",
		//   does: "它做什么，现在时",
		//   ui: "src/…",
		//   expect: "怎么观察它确实工作",
		// }),
	}),
});
`;

const SCRIPTS: Record<string, string> = {
	features: "domain-ts render --map docs/features/map.ts",
	"features:check": "domain-ts check --map docs/features/map.ts",
	"features:drift": "domain-ts drift --map docs/features/map.ts --repo .",
};

export interface InitResult {
	mapPath: string;
	created: boolean;
	scriptsAdded: string[];
}

export async function init(repo: string, force = false): Promise<InitResult> {
	const root = resolve(repo.replace(/^~(?=\/|$)/, process.env.HOME ?? "~"));
	const dir = join(root, "docs", "features");
	const mapPath = join(dir, "map.ts");
	if (existsSync(mapPath) && !force) return { mapPath, created: false, scriptsAdded: [] };
	mkdirSync(dir, { recursive: true });
	await writeFile(mapPath, TEMPLATE);

	const scriptsAdded: string[] = [];
	const pkgPath = join(root, "package.json");
	if (existsSync(pkgPath)) {
		const pkg = JSON.parse(await readFile(pkgPath, "utf8")) as { scripts?: Record<string, string> };
		pkg.scripts ??= {};
		for (const [name, cmd] of Object.entries(SCRIPTS)) {
			if (pkg.scripts[name]) continue;
			pkg.scripts[name] = cmd;
			scriptsAdded.push(name);
		}
		if (scriptsAdded.length) await writeFile(pkgPath, JSON.stringify(pkg, null, 2) + "\n");
	}
	return { mapPath, created: true, scriptsAdded };
}