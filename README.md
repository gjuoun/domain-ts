# domain-ts

Write a feature map as a typed domain language: **nested objects derive the keys**, and three gates prove the map still points at the code.

```ts
import { makeDsl } from "@gjuoun/domain-ts";

const { area, feature, defineMap } = makeDsl();

export const map = defineMap({
  session: area("Session", {
    ws: feature({
      entry: "src/server.ts",
      expect: "no id or invalid id → 400; a non-ws request → 426; cross-origin → 403",
      children: {
        protocol: feature({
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

`npx domain-ts init --repo .` (or `bunx`) writes `docs/features/map.ts` and adds three package scripts (`features`, `features:check`, `features:drift`). `init` is idempotent: an existing map is never overwritten (`--force` does), only missing scripts are added. The scaffold fails `features:check` with `empty map: no nodes` until you write the first real node — an empty map is not a pass, it is "not written yet".

A map is a TypeScript module, so loading it needs a runtime that can read `.ts`: Bun natively, Node from 22.18 (type stripping on by default).

## The map file

Core is three fields — `entry`, `dependsOn`, `expect`:

- `entry` — required on every node: where the node enters the code. A string or `{ file, symbol? }`; `drift` checks the file exists.
- `expect` — always: what you should observe when it works.
- `dependsOn` — a checkable dependency edge between keys; a dangling reference fails `check`.

`status` vocabulary is per repo — write it in the node literals, never generalise it. Everything else (`does`, `ui`, `api`, `kind`, `test`, `fields`, `see`, `gaps`) is repo vocabulary: declare it on your own fields type with `makeDsl<MyFields>()`. `export const LABELS` (status → display name) and `export const PROFILE` are picked up by the CLI when present.

## CLI

```bash
bunx domain-ts render --map docs/features/map.ts            # markdown view
bunx domain-ts check  --map docs/features/map.ts            # structure gate
bunx domain-ts drift  --map docs/features/map.ts --repo .   # pointer gate
bunx domain-ts query session-ws-protocol --map docs/features/map.ts
```

Three gates: `check` (status, `entry`, `expect`, PROFILE required/list fields, dangling `dependsOn`), `drift` (`entry` file exists, plus PROFILE fields declared `exists`/`rg`), `tsc` (symbol bindings and the key union).

## Extending the core (PROFILE)

A repo adds its own fields by declaring a PROFILE — plain data the gates read to validate, drift-check and render those fields:

```ts
export const PROFILE = {
  ui: { kind: "file", drift: "exists", required: true },
  config: { kind: "symbol", drift: "rg" },
} as const;
```

Export it from the map module and the CLI picks it up; programmatically pass it as `check(map, { isStatus, profile: PROFILE })`, `drift(map, repo, PROFILE)`, `render(map, labels, PROFILE)`. Typed nodes use the single-parameter `Def<MyFields>`, where `MyFields` carries `status` plus your own fields.

## Example

[`examples/fish-shop.ts`](examples/fish-shop.ts) — a full-stack map: storefront, checkout, account, staff admin, and the API and tables behind them, in one tree. Copy it and rename the fields to your domain; the generic core is what you keep.

## What is not in the SDK

The **generation flow** — interviewing the repo, enumerating surfaces, writing nodes, resolving corrections — is judgement, not code. It lives in the `/jun` skill. The SDK only guarantees that a written map never quietly becomes a lie.

## Versioning

- 0.x: a `Def` shape change is major, a new gate is minor.
- 0.3.0: **breaking** — core shrinks to `entry` / `dependsOn` / `expect`; `status` stays on `NodeFields`; other fields move to each repo's fields type. `entry` is required on every node and drift-checked.
- 0.2.0: additive — typed pointers, `dependsOn`, PROFILE-driven gates.

---

中文版：[README.zh.md](./README.zh.md)
