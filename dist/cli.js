#!/usr/bin/env node
var __rewriteRelativeImportExtension = (this && this.__rewriteRelativeImportExtension) || function (path, preserveJsx) {
    if (typeof path === "string" && /^\.\.?\//.test(path)) {
        return path.replace(/\.(tsx)$|((?:\.d)?)((?:\.[^./]+?)?)\.([cm]?)ts$/i, function (m, tsx, d, ext, cm) {
            return tsx ? preserveJsx ? ".jsx" : ".js" : d && (!ext || !cm) ? m : (d + ext + "." + cm.toLowerCase() + "js");
        });
    }
    return path;
};
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { flatten, makeDsl } from "./dsl.js";
import { check, drift, query, render } from "./gates.js";
import { init } from "./init.js";
const argv = process.argv.slice(2);
const flag = (name, fallback) => {
    const i = argv.indexOf(name);
    const v = i === -1 ? undefined : argv[i + 1];
    return v && !v.startsWith("--") ? v : fallback;
};
const positional = argv.filter((a, i) => !a.startsWith("--") && !(i > 0 && argv[i - 1]?.startsWith("--")));
const sub = positional[0] ?? "render";
const arg = positional[1];
const mapPath = resolve(flag("--map", "docs/features/map.ts"));
const repoPath = flag("--repo", ".");
const statuses = flag("--statuses", "");
if (sub === "init") {
    const result = await init(repoPath, argv.includes("--force"));
    if (!result.created) {
        console.error(`already exists: ${result.mapPath} (pass --force to overwrite)`);
        process.exit(1);
    }
    console.log(`created: ${result.mapPath}`);
    if (result.scriptsAdded.length)
        console.log(`package.json scripts added: ${result.scriptsAdded.join(", ")}`);
    console.log("next: write the first node, then run features:check — it fails until the map is real");
    process.exit(0);
}
const mod = (await import(__rewriteRelativeImportExtension(pathToFileURL(mapPath).href)));
if (!mod.map) {
    console.error(`no \`map\` export in ${mapPath}`);
    process.exit(1);
}
const vocabulary = statuses
    ? statuses.split(",").map((s) => s.trim())
    : (mod.STATUSES ?? [...new Set(flatten(mod.map).map((r) => r.def.status))]);
const { isStatus } = makeDsl(vocabulary);
if (sub === "render") {
    console.log(render(mod.map, mod.LABELS ?? {}));
}
else if (sub === "check") {
    const problems = check(mod.map, { isStatus });
    if (problems.length) {
        for (const p of problems)
            console.error(`problem: ${p}`);
        process.exit(1);
    }
    console.log(`ok: ${flatten(mod.map).length} nodes, ${Object.keys(mod.map).length} areas`);
}
else if (sub === "drift") {
    const problems = drift(mod.map, repoPath);
    if (problems.length) {
        for (const p of problems)
            console.error(`drift: ${p}`);
        process.exit(1);
    }
    console.log(`ok: every ui/api pointer still resolves in ${repoPath}`);
}
else if (sub === "query") {
    if (!arg) {
        console.error("usage: domain-ts query <key>");
        process.exit(1);
    }
    const hit = query(mod.map, arg);
    if (!hit) {
        console.error(`not found: ${arg}`);
        process.exit(1);
    }
    console.log(JSON.stringify(hit, null, 2));
}
else {
    console.error(`unknown subcommand: ${sub} (init | render | check | drift | query)`);
    process.exit(1);
}
