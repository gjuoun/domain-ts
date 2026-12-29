# domain-ts

Write a feature map as a typed domain language: **nested objects derive the keys**, and three gates prove the map still points at the code.

```ts
import { makeDsl } from "@gjuoun/domain-ts";

const { area, feature, defineMap } = makeDsl();

export const map = defineMap({
  session: area("Session", {
    ws: feature({
      status: "live",
      entry: "src/server.ts",
      expect: "no id or invalid id → 400; a non-ws request → 426; cross-origin → 403",
      children: {
        protocol: feature({
          status: "live",
          entry: "src/protocol.ts",
          expect: "after a resize frame the PTY reports the new rows and cols",
        }),
      },
    }),
  }),
});
```

That yields `session-ws` and `session-ws-protocol`. Duplicate keys are impossible by construction — not by convention, by shape.

## Why not markdown

A map rots, and **a rotten map is worse than no map**: an agent acts confidently on a stale premise. So three things have to hold:

1. **Keys come from nesting**, not hand-written strings — a collision cannot happen.
2. **Fields bind to verifiable pointers** — when the `entry` file disappears, a gate goes red.
3. **Every node carries `expect`** — what you should observe, not just what it is.

Markdown survives as a *generated view*, never as the source.

## Install

```bash
npm i -D @gjuoun/domain-ts     # Node ≥ 22.18
bun add -d @gjuoun/domain-ts   # Bun ≥ 1.3
```

The package ships the `domain-ts` CLI. Run it from a project where the package is installed (`npx domain-ts …` or `bunx domain-ts …`) — npm also has an unrelated unscoped `domain-ts` package, so a bare `bunx domain-ts` without the local install fetches the wrong thing.

`npx domain-ts init --repo .` writes `docs/features/map.ts` and adds three package scripts (`features`, `features:check`, `features:drift`). `init` is idempotent: an existing map is never overwritten (`--force` does), only missing scripts are added. The scaffold fails `features:check` with `empty map: no nodes` until you write the first real node — an empty map is not a pass, it is "not written yet".

A map is a TypeScript module, so loading it needs a runtime that can read `.ts`: Bun natively, Node from 22.18 (type stripping on by default).

## The map file

Core is three fields — `entry`, `dependsOn`, `expect` — plus `status` from your fields type:

- `entry` — required on every node: where the node enters the code. A string or `{ file, symbol? }`; `drift` checks the file exists.
- `expect` — always: what you should observe when it works.
- `dependsOn` — a checkable dependency edge between keys; a dangling reference fails `check`.
- `status` — vocabulary is per repo: write it in the node literals, never generalise it.

Everything else (`does`, `ui`, `api`, `kind`, `test`, `fields`, `see`, `gaps`) is repo vocabulary: declare it on your own fields type with `makeDsl<MyFields>()`. `export const LABELS` (status → display name) is picked up by the CLI when present.

## CLI

```bash
npx domain-ts render --map docs/features/map.ts            # markdown view — every field
npx domain-ts check  --map docs/features/map.ts            # structure gate
npx domain-ts drift  --map docs/features/map.ts --repo .   # pointer gate
npx domain-ts query session-ws-protocol --map docs/features/map.ts
npx domain-ts query ws-protocol --map docs/features/map.ts # partial term → the node, or candidates
npx domain-ts list --map docs/features/map.ts              # every key: key [status] — does
```

Three gates: `check` (status, `entry`, `expect`, dangling `dependsOn`), `drift` (`entry` file exists), and `tsc` (the map is a typed module: `MapKeys<typeof map>` is the union of every key path, and `Def<MyFields>` makes every node — children included — carry your fields).

`render` writes the generated view: every field, in declaration order — the core three plus your repo vocabulary. Arrays of objects become sub-bullets, scalars join with ` · `, and `entry` renders as `file#symbol`.

`query <term>` takes one or more terms. An exact key prints its node block; otherwise the term is matched against the key and every field value (whitespace-separated tokens all have to match) — one hit prints the node, several print a candidate list (`key [status] — does`), none exits 1. `--json` prints the structured `{ key, area, depth, def, parent, ancestors }` hit instead (an array when a term has several hits). `list` (or `query` with no key) prints the whole index; `--status <s>` filters it.

## Example

[`examples/fish-shop.ts`](examples/fish-shop.ts) — a full-stack map: storefront, checkout, account, staff admin, and the API and tables behind them, in one tree. Copy it and rename the fields to your domain; the generic core is what you keep.

## What is not in the SDK

The **generation flow** — interviewing the repo, enumerating surfaces, writing nodes, resolving corrections — is judgement, not code. It lives in the `feature-map` skill, not in this package. The SDK only guarantees that a written map never quietly becomes a lie.

## Versioning

- 0.x: a `Def` shape change is major, a new gate is minor.
- 0.4.0: `render` prints every field (repo vocabulary included); `query` resolves partial terms and searches field text, prints the node block by default and `--json` for the structured hit; `list` prints the key index.
- 0.3.0: **breaking** — core shrinks to `entry` / `dependsOn` / `expect`; `status` stays on `NodeFields`; other fields move to each repo's fields type. `entry` is required on every node and drift-checked.
- 0.2.0: additive — typed pointers, `dependsOn`.

---

中文版：[README.zh.md](./README.zh.md)
