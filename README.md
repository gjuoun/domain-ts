# domain-ts

Write a feature map as a typed domain language: **nested objects derive the keys**, and three gates prove the map still points at the code.

```ts
session: area("Session", {
  ws: feature({
    api: "/ws",
    expect: "no id or invalid id → 400; a non-ws request → 426; cross-origin → 403",
    children: {
      protocol: feature({
        ui: "src/protocol.ts",
        fields: ["INPUT", "RESIZE"],
        expect: "after a resize frame the PTY reports the new rows and cols",
      }),
    },
  }),
}),
```

That yields `session-ws` and `session-ws-protocol`. Duplicate keys are impossible by construction — not by convention, by shape.

## Why not markdown

A map rots, and **a rotten map is worse than no map**: an agent acts confidently on a stale premise. So three things have to hold:

1. **Keys come from nesting**, not hand-written strings — a collision cannot happen.
2. **Fields bind to verifiable pointers** — when a `ui` file disappears or an `api` string is no longer in the repo, a gate goes red.
3. **Every node carries `expect`** — what you should observe, not just what it is.

Markdown survives as a *generated view*, never as the source.

## Install

```bash
bun add -d github:gjuoun/domain-ts     # Bun
npm i -D github:gjuoun/domain-ts       # Node
```

`bunx domain-ts init --repo .` (or `npx domain-ts init --repo .`) writes `docs/features/map.ts` and adds three package scripts.

`init` is idempotent: an existing map is never overwritten (`--force` does), only missing scripts are added.

The scaffold fails `features:check` with `empty map: no nodes` until you write the first real node. That is deliberate — an empty map is not a pass, it is "not written yet".

## Runs on Node and Bun

The published artifact is compiled to `dist/` (JS plus `.d.ts`) and uses only `node:` APIs, so it runs on Node ≥ 22.18 and on Bun ≥ 1.3.

One caveat follows from the design: a map is a TypeScript module, so loading it needs a runtime that can read `.ts`. Bun does it natively; Node does it from 22.18, where type stripping is on by default. On an older Node, compile the map first or run the CLI through Bun.

## The map file

```ts
import { makeDsl } from "@gjuoun/domain-ts";

// status vocabulary belongs to the repo: write it in the node literals below.
export const LABELS = { live: "public", gated: "signed in", client: "customer" } as const;

const { area, feature, defineMap } = makeDsl();

export const map = defineMap({
  home: area("Home", {
    masthead: feature({
      status: "live",
      does: "site name and the signed-in entry point",
      entry: "src/components/Masthead.tsx",
      expect: "signed out, the page shows Sign in; signed in, it shows an avatar menu",
    }),
  }),
});
```

Core is only three fields: `entry`, `dependsOn`, `expect`.

- `entry` — required on every node: where the node enters the code. A string or `{ file, symbol? }`; `drift` checks the file exists.
- `expect` — always: what you should observe when it works.
- `dependsOn` — a checkable dependency edge between keys; a dangling reference fails `check`.
- `status` vocabulary is per repo. A site with an IDX compliance wall needs `gated` / `client`; a local terminal app needs `live` / `stub`. Never generalise the vocabulary.
- Segment names are kebab-case (`"tab-bar"`), because the segment *is* a key segment.
- Everything else — `does`, `ui`, `api`, `kind`, `test`, `fields`, `see`, `gaps` — is repo vocabulary: declare it on your own fields type (`makeDsl<MyFields>()`), copy one of the examples.

## API

```ts
import { makeDsl, flatten, type MapKeys, type FeatureMap } from "@gjuoun/domain-ts";
import { check, drift, render, query } from "@gjuoun/domain-ts/gates";
```

`MapKeys<typeof map>` is the union of every key path, computed at the type level, so a reference to a key that does not exist fails typecheck.

## Extending the core (PROFILE)

The core `Def` is intentionally small. A repo adds its own fields by declaring a PROFILE — plain data the gates read to validate, drift-check and render those fields:

```ts
export const PROFILE = {
  ui: { kind: "file", drift: "exists", required: true },
  config: { kind: "symbol", drift: "rg" },
} as const;
```

Export it from the map module and the CLI picks it up; programmatically pass it as `check(map, { isStatus, profile: PROFILE })`, `drift(map, repo, PROFILE)`, `render(map, labels, PROFILE)`. For typed nodes, use the single-parameter form `Def<MyFields>`, where MyFields carries `status` plus your own fields — `Def` is built as `Extended<CoreDef, F>` internally, and F defaults to `NodeFields` (`status` only, plus the three core fields).

Templates are examples, not presets. `examples/` ships copy-and-adapt starting points — frontend/UI, backend service, full-stack (fish-shop: UI + state + REST + tables in one tree), component library — rename the fields to your domain. Nothing forces any of them; extensibility stays with the generic core.

## CLI

```bash
bunx domain-ts render --map docs/features/map.ts            # markdown view
bunx domain-ts check  --map docs/features/map.ts            # structure gate
bunx domain-ts drift  --map docs/features/map.ts --repo .   # pointer gate
bunx domain-ts query session-ws-protocol --map docs/features/map.ts
```

Three gates: `check` (status, `entry`, `expect`, PROFILE required/list fields, dangling `dependsOn`), `drift` (`entry` file exists, plus PROFILE fields declared as `exists`/`rg`), `tsc` (symbol bindings and the key union).

## What is not in the SDK

The **generation flow** — interviewing the repo, enumerating surfaces, writing nodes, resolving corrections — is judgement, not code. It lives in the `/jun` skill. The SDK only guarantees that a written map never quietly becomes a lie.

## Consuming and versioning

- Development: `file:../domain-ts` or `bun link`
- CI: a git dependency (`github:gjuoun/domain-ts`)
- Not published to npm
- 0.x: a `Def` shape change is major, a new gate is minor
- 0.3.0: **breaking** — core shrinks to `entry` / `dependsOn` / `expect`. `status` stays on `NodeFields`; `does`, `ui`, `api`, `at`, `kind`, `verify`, `fields`, `see`, `gaps` move to each repo's fields type. `entry` is required on every node and drift-checked. `check` drops the `empty does` and dangling `see` gates; `render` prints core fields plus PROFILE fields only.
- 0.2.0: additive — typed pointers, `verify`/`dependsOn`/`kind`, PROFILE-driven gates. Existing maps and string pointers keep working unchanged.

---

中文版：[README.zh.md](./README.zh.md)
## Examples

Two, for two different reasons.

**`examples/super-web.ts`** — a real repo ([super-web](https://github.com/gjuoun/super-web), a web terminal). 14 nodes over 4 areas, every pointer resolves against the actual source, so `drift` is a real gate here rather than a demo.

**`examples/fish-shop.ts`** — an ordinary web app: storefront, checkout, account, staff admin, and the API and tables behind them, in one tree. Frontend and backend nodes sit side by side, so the same map answers "what does this page do" and "which endpoint backs it". It has no repo behind it, so `check` applies and `drift` does not — that is the honest split: structure can be shown, pointer validity cannot be faked.

**`examples/backend-service.ts`** — a backend project: REST gateway, CLI command and worker queue, with typed fields `entry` / `cmd` / `config` / `queue` declared on `BackendFields`.

**`examples/component-library.ts`** — a UI component library: the `look` / `states` / `checks` contract, with the single-parameter `Def<ComponentFields>` spelled out (ComponentFields carries status + look/states/checks; every node, children included, must carry the fields). Frontend-only maps are the same shape minus the backend fields; full-stack maps compose both in one tree (fish-shop).

```bash
bun run check        # super-web structure
bun run check:fish   # fish-shop structure
bun run drift        # super-web pointers
bun run render:fish  # the fish-shop map as markdown
```