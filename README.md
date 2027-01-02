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
npx domain-ts export --map docs/features/map.ts --out map.json # canonical JSON (stdout without --out)
npx domain-ts query session-ws-protocol --map docs/features/map.ts
npx domain-ts query ws-protocol --map docs/features/map.ts # partial term → the node, or candidates
npx domain-ts list --map docs/features/map.ts              # every key: key [status] — does
npx domain-ts check  --map map.json                        # canonical JSON in — every command reads it
```

Three gates: `check` (status, `entry`, `expect`, dangling `dependsOn`), `drift` (`entry` file exists), and `tsc` (the map is a typed module: `MapKeys<typeof map>` is the union of every key path, and `Def<MyFields>` makes every node — children included — carry your fields).

`render` writes the generated view: every field, in declaration order — the core three plus your repo vocabulary. Arrays of objects become sub-bullets, scalars join with ` · `, and `entry` renders as `file#symbol`.

`query <term>` takes one or more terms. An exact key prints its node block; otherwise the term is matched against the key and every field value (whitespace-separated tokens all have to match) — one hit prints the node, several print a candidate list (`key [status] — does`), none exits 1. `--json` prints the structured `{ key, area, depth, def, parent, ancestors }` hit instead (an array when a term has several hits). `list` (or `query` with no key) prints the whole index; `--status <s>` filters it.

**JSON in and out.** `export --map <map.ts> [--out <path>]` prints the canonical JSON document ([`spec/README.md`](spec/README.md)) to stdout, or writes it to `--out`; labels and statuses come from the map module (`LABELS` / `STATUSES`) or `--statuses`. `--map` accepts either a `.ts` map module or a canonical `.json` document for every command — `render`, `check`, `drift`, `export`, `query`, `list` — so a map exported by TypeScript is the same JSON the other language packages consume.

## Example

[`packages/ts/examples/fish-shop.ts`](packages/ts/examples/fish-shop.ts) — a full-stack map: storefront, checkout, account, staff admin, and the API and tables behind them, in one tree. Copy it and rename the fields to your domain; the generic core is what you keep.

## Authoring surface

Each package's authoring surface for the same fish-shop slice — `storefront.catalog` with its `filter` child — in all five languages. Every snippet below is copied from that package's landed example, not invented. The TypeScript record literal is the shape to beat; where a language cannot match it, the note says so.

**TypeScript** — [`packages/ts/examples/fish-shop.ts`](packages/ts/examples/fish-shop.ts) (reference): one record literal per node, optional keys omitted, `children` inline.

```ts
storefront: area("Storefront", {
  catalog: feature({
    status: "live",
    does: "browse every fish the shop sells, filterable and sortable",
    entry: "src/pages/catalog.tsx",
    expect: "an empty filter result shows the empty state, not a blank page",
    children: {
      filter: feature({
        status: "live",
        does: "narrows the catalog by species and by availability",
        entry: "src/components/CatalogFilters.tsx",
        expect: "choosing salmon drops the URL into the filter and the grid to salmon only",
      }),
    },
  }),
}),
```

**Python** — [`packages/py/examples/sample.py`](packages/py/examples/sample.py): keyword-argument calls nest the same way (`area(..., catalog=feature(..., children=nodes(...)))`); pointers and checks are dict/list literals and `children` is the `nodes(...)` helper rather than an inline `{ ... }`. Same tree, no static type gate (`tsc` is TS-only).

```python
storefront=area(
    "Storefront",
    catalog=feature(
        status="live",
        does="browse every fish the shop sells, filterable and sortable",
        entry={"file": "src/catalog.ts", "symbol": "Catalog"},
        checks=[
            {
                "file": "src/filter.ts",
                "assertion": "an empty filter result shows the empty state",
            }
        ],
        expect="an empty filter result shows the empty state, not a blank page",
        children=nodes(
            filter=feature(
                status="live",
                does="narrows the catalog by species and availability",
                entry="src/filter.ts",
                dependsOn=["storefront-catalog"],
                expect="choosing salmon shows only salmon",
            ),
        ),
    ),
),
```

**Go** — [`packages/go/examples/sample/main.go`](packages/go/examples/sample/main.go): a nested struct literal with the same tree; every non-empty field is spelled out as a Go struct field, empty fields are omitted as zero values (the sample literal omits e.g. `Fields`/`Extra` on catalog/filter), `Key:` replaces the map key, and `entry` uses the `domaints.File` / `domaints.Symbol` constructors. Repo fields go in `Extra`.

```go
{
	Key:  "storefront",
	Name: "Storefront",
	Nodes: []domaints.Node{
		{
			Key:       "catalog",
			Status:    "live",
			Does:      "browse every fish",
			Entry:     domaints.Symbol("src/catalog.ts", "Catalog"),
			DependsOn: []string{"storefront-home"},
			Expect:    "an empty filter result shows the empty state",
			Children: []domaints.Node{
				{
					Key:       "filter",
					Status:    "live",
					Does:      "narrows the catalog",
					Entry:     domaints.File("src/filter.ts"),
					DependsOn: []string{"storefront-catalog"},
					Expect:    "choosing salmon keeps only salmon",
				},
			},
		},
	},
},
```

**Rust** — [`packages/rust/examples/sample.rs`](packages/rust/examples/sample.rs): the `feature_map!` macro is the closest match to the TS literal — `children: { ... }` inline, `entry: { file, symbol }` map literal; commas are required between entries, a trailing comma is optional.

```rust
storefront: "Storefront" {
    catalog: {
        status: "live",
        does: "browse every fish the shop sells, filterable and sortable",
        entry: {
            file: "src/catalog.ts",
            symbol: "Catalog"
        },
        checks: [
            {
                file: "src/filter.ts",
                assertion: "an empty filter result shows the empty state"
            }
        ],
        expect: "an empty filter result shows the empty state, not a blank page",
        children: {
            filter: {
                status: "live",
                does: "narrows the catalog by species and availability",
                entry: "src/filter.ts",
                dependsOn: ["storefront-catalog"],
                expect: "choosing salmon shows only salmon"
            }
        }
    }
}
```

**Grace** — [`packages/grace/examples/sample.grace`](packages/grace/examples/sample.grace): the whole example copied verbatim below (comment, `use`, `build()` and `main()`) — a `MapDoc` struct literal whose areas hold one `feature(segment, Shape { ... })` call per node, each node a shape struct literal reflected at comptime by `feature[T]` with `children` nested inline. Grace cannot express the TS record literal — no optional-key struct literal, no field defaults, no struct spread, no named-argument or default-parameter semantics (probed on grace 0.5.7; evidence in `packages/grace/probes/must_fail/`, see the floor note in [`packages/grace/README.md`](packages/grace/README.md)): struct literals require every declared field (`error[missing_field]`) and call labels are positional (`error[arity_mismatch]`), so C6 uses one shape struct per key combination — `lib` ships common `Shape*` shapes, a new key combination needs a new shape, and new vocabulary may need a new comptime branch in `feature[T]`. The shape-name token itself is a floor cost: a catalog node must write `ShapeWithEntrySymbolDependsOnChildren { ... }` where TS writes `feature({ ... })` — the name repeats the keys below it; systematic and unambiguous, but verbose. Parity with the TS shape is not claimed — that is the Grace floor.

```grace
// Native Grace feature-map example: emits packages/grace/examples/sample.json.
// Run from packages/grace: grace run examples/sample.grace > examples/sample.json
// Nodes are generic shape struct literals: feature(segment, Shape { key: value, ... }).

use std.io
use lib.{MapDoc, EntrySymbol, ShapeBase, ShapeWithDependsOn, ShapeWithFields, ShapeWithEntrySymbolDependsOnChildren, area, feature, label}

fn build() -> MapDoc {
    MapDoc {
        statuses: ["live", "wip", "stub"],
        labels: [
            label("live", "可用"),
            label("wip", "进行中"),
            label("stub", "占位"),
        ],
        areas: [
            area("storefront", "Storefront", [
                feature("home", ShapeBase {
                    status: "live",
                    does: "landing page",
                    entry: "src/home.ts",
                    expect: "the landing page renders",
                }),
                feature("catalog", ShapeWithEntrySymbolDependsOnChildren {
                    status: "live",
                    does: "browse every fish",
                    entrySymbol: EntrySymbol {
                        file: "src/catalog.ts",
                        symbol: "Catalog",
                    },
                    dependsOn: ["storefront-home"],
                    expect: "an empty filter result shows the empty state",
                    children: [
                        feature("filter", ShapeWithDependsOn {
                            status: "live",
                            does: "narrows the catalog",
                            entry: "src/filter.ts",
                            dependsOn: ["storefront-catalog"],
                            expect: "choosing salmon keeps only salmon",
                        }),
                        feature("sort", ShapeWithDependsOn {
                            status: "wip",
                            does: "orders the grid",
                            entry: "src/sort.ts",
                            dependsOn: ["storefront-catalog-filter"],
                            expect: "switching sort reorders the grid",
                        }),
                    ],
                }),
                feature("promo", ShapeBase {
                    status: "stub",
                    does: "seasonal banner",
                    entry: "src/promo.ts",
                    expect: "the banner hides when there is no promotion",
                }),
            ]),
            area("data", "Data", [
                feature("schema", ShapeWithFields {
                    status: "live",
                    does: "the tables behind the shop",
                    entry: "src/schema.sql",
                    fields: ["fish", "stock"],
                    expect: "orders keep the price at the time of sale",
                }),
            ]),
        ],
    }
}

fn main() -> i64 {
    let doc = build()
    io.print(doc.canonical_json())
    0
}
```

Grace is also optional in conformance: `conformance/run-grace.sh` is wired into `run-all.sh` but skipped unless `GRACE` points at a built compiler, and its Tier 2 views are smoke-tested without a golden diff (see [Language packages](#language-packages)).

## Language packages

The canonical JSON contract ([`spec/README.md`](spec/README.md)) is implemented natively outside TypeScript — no TS runtime needed. `bash conformance/run-all.sh` is the baseline: it discovers `conformance/run-*.sh`, runs **ts, py, go, rust as required** (a missing runner or any failing step exits non-zero immediately) and treats **grace as optional** — it prints a `SKIP` line and exits 0 when `GRACE` is unset or no grace compiler is found, and never reports a pass for it. Each `run-<lang>.sh` runs its language's native tests and fmt/lint (`bun test` + `bunx tsc --noEmit` in `run-ts.sh`, `python3 -m unittest` in `run-py.sh`, `gofmt -l` / `go vet` / `go test` in `run-go.sh`, `cargo test` in `run-rust.sh`); `run-all.sh` only adds `cargo clippy -- -D warnings`, which the runners do not cover.

### Tier 1 parity (conformance-gated)

Every runner loads `conformance/fixtures/<name>.json`, compares `flatten` (exact), `keys` (sorted unique), `check` and `drift` (sorted, duplicates kept) with `<name>.expected.json`, and is executed by `run-all.sh`:

| Package | Language | Tier 1 fixtures | Runner | Native tests + fmt/lint | `run-all.sh` |
| --- | --- | --- | --- | --- | --- |
| `packages/ts` | TypeScript | reference implementation | `conformance/run-ts.sh` | `bun test`, `bunx tsc --noEmit` | required |
| `packages/py` | Python | matches fixtures | `conformance/run-py.sh` | `python3 -m unittest` | required |
| `packages/go` | Go | matches fixtures | `conformance/run-go.sh` | `gofmt -l`, `go vet`, `go test` | required |
| `packages/rust` | Rust | matches fixtures | `conformance/run-rust.sh` | `cargo test`, `cargo clippy -- -D warnings` | required |
| `packages/grace` | Grace (egoist/grace) | implemented; passes when `GRACE` points at a built compiler | `conformance/run-grace.sh` | covered by the runner | optional — `SKIP` unless `GRACE` points at a grace compiler |

Grace is optional: `conformance/run-grace.sh` is wired into `run-all.sh`, which prints `SKIP: conformance/run-grace.sh (... optional language)` and exits 0 when `GRACE` is unset or no grace binary is found. When `GRACE` points at a built grace compiler (build it from source: `git clone https://github.com/egoist/grace && cd grace && sh bootstrap/build.sh`, binary at `build/grace`), `run-all.sh` runs the runner and it passes: Tier 1 fixtures, the example builder (`sample.json` regenerated byte-identically), and the CLI `check`/`drift`/`render`/`list`/`flatten` on `sample.json`.

### Tier 2 parity (not conformance-gated — gaps listed)

Tier 2 (render / query / list / export) has no cross-language fixture contract; `spec/README.md` §6 keeps it out of Tier 1 conformance. Coverage differs by package, and the missing surface is listed as a gap, not hidden:

| Package | render | list | query / search | export (`map → JSON`) | `init` | How Tier 2 is checked |
| --- | --- | --- | --- | --- | --- | --- |
| `packages/ts` | yes (reference) | yes | yes (partial terms, field search, `--json`) | yes (`export`, `--out`) | yes | TS unit tests (`packages/ts/test`) |
| `packages/py` | yes | yes | **gap — not implemented** | n/a — reads canonical JSON; native builder emits it | **gap** | `render`/`list` against TS-generated goldens in unittest |
| `packages/go` | yes | yes | **gap — not implemented** | n/a | **gap** | `render`/`list` compared with the reference output in `go test`; smoke-run in `run-go.sh` |
| `packages/rust` | yes | yes | **gap — not implemented** | n/a | **gap** | `render`/`list` against TS-generated goldens in `cargo test` (plus a `flatten` CLI) |
| `packages/grace` | implemented per package README | implemented per package README | **gap — not implemented** | n/a | **gap** | smoke-tested by `run-grace.sh` (`render`/`list`/`flatten` run on `sample.json`, no golden diff); requires `GRACE` |

Known Tier 2 gaps, stated plainly: only TypeScript implements `query`/search, `export`, and `init`; Python, Go, Rust and Grace have no query search, so partial-term lookup and structured `--json` hits are TS-only. Go has no `flatten` subcommand (flatten lives in its library and fixtures); Python, Rust and Grace add `flatten --map` as JSON rows. Grace Tier 2 is smoke-tested (no golden diff) when `GRACE` points at a built compiler. Python and Rust render/list are pinned to TS-generated goldens; Go pins its render/list inside `go test`; none of them is a cross-language Tier 2 conformance suite yet.

## What is not in the SDK

The **generation flow** — interviewing the repo, enumerating surfaces, writing nodes, resolving corrections — is judgement, not code. It lives in the `feature-map` skill, not in this package. The SDK only guarantees that a written map never quietly becomes a lie.

## Versioning

- 0.x: a `Def` shape change is major, a new gate is minor.
- 0.4.0: `render` prints every field (repo vocabulary included); `query` resolves partial terms and searches field text, prints the node block by default and `--json` for the structured hit; `list` prints the key index.
- 0.3.0: **breaking** — core shrinks to `entry` / `dependsOn` / `expect`; `status` stays on `NodeFields`; other fields move to each repo's fields type. `entry` is required on every node and drift-checked.
- 0.2.0: additive — typed pointers, `dependsOn`.

---

中文版：[README.zh.md](./README.zh.md)
