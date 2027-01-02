# domain-ts-grace

Grace package for the canonical feature-map contract (`spec/README.md`):
a native builder, Tier1 gates (`flatten`, `check`, `drift`) and the text
views (`render`, `list`) over canonical JSON. Written in the
[egoist/grace](https://github.com/egoist/grace) dialect using `std.json`,
`std.fs` and `std.str`; no TypeScript runtime is involved.

## Layout

```
packages/grace/
  package.grace                 # entry: src/main.grace, caps: Stdio + FsRead
  src/lib.grace                 # canonical document model, builder, gates, views
  src/main.grace                # CLI: flatten/check/drift/render/list
  src/conformance.grace         # Tier1 fixture runner
  examples/sample.grace         # native builder -> examples/sample.json
  examples/sample.json          # checked-in canonical JSON (byte-identical)
  examples/sample.repo/         # files sample.json's entries point at
```

## Quick start

```bash
# build the compiler: git clone https://github.com/egoist/grace
#                     cd grace && sh bootstrap/build.sh   -> build/grace
GRACE=/abs/path/to/grace

# native builder -> canonical JSON (byte-identical to examples/sample.json)
cd packages/grace && "$GRACE" run examples/sample.grace > /tmp/sample.json
diff -u examples/sample.json /tmp/sample.json

# CLI over canonical JSON
cd packages/grace && "$GRACE" run src/main.grace flatten --map examples/sample.json
cd packages/grace && "$GRACE" run src/main.grace check   --map examples/sample.json
cd packages/grace && "$GRACE" run src/main.grace drift   --map examples/sample.json --repo examples/sample.repo
cd packages/grace && "$GRACE" run src/main.grace render  --map examples/sample.json
cd packages/grace && "$GRACE" run src/main.grace list    --map examples/sample.json
```

`check` accepts `--statuses a,b`; `list` accepts `--status <s>`; `--help`
and `--version` are supported.

## Declarative authoring surface

`examples/sample.grace` builds the map as a `MapDoc` struct literal whose areas
contain one `feature(segment, Shape { ... })` call per node (C6): the node's
fields are a shape struct literal reflected at comptime by `feature[T]`, with
`children` nested inline. Excerpt from `examples/sample.grace` — `use` through
`build()` verbatim (`main()` omitted):

```grace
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
```

Shapes and helpers exported by `lib`: `EntrySymbol`, `ShapeBase`,
`ShapeWithDependsOn`, `ShapeWithFields`,
`ShapeWithEntrySymbolDependsOnChildren`, `ShapeWithApi`,
`ShapeWithChildren`, `ShapeWithApiChildren`, `ShapeWithGaps`, and `area`,
`feature`, `label`. Fields are emitted in the order `Type.fields(T)` reflects
from the struct declaration; `MapDoc` emits `version`, `map`, `statuses`
(derived from node statuses in flatten order when empty) and `labels`.

The old call-list helpers — `node(segment, [fields...])` with `status(...)`,
`does(...)`, `expect(...)`, `entry(...)`, `entry_symbol(...)`,
`depends_on([...])`, `fields([...])`, `children([...])`, `field(name, value)`,
`field_raw(name, json)`, `string_array(name, items)` — remain in `lib` as
legacy: existing maps keep compiling, but new maps use
`feature(segment, Shape { ... })`.

### Grace floor note (probes in `probes/must_fail/`, grace 0.5.7)

The task bar is `fish-shop.ts`: one record/struct literal per node with
optional keys omitted and nested `children` inline. Grace 0.5.7 struct literals
require every declared field, call labels are positional, and there are no
defaults or spread. The must-fail probes and their diagnostics:

| Form | Probe (`probes/must_fail/`) | Result |
|---|---|---|
| Struct literal omitting a field | `missing_field.grace` — `P { x: 1 }` on 2-field `P` | `error[missing_field]` — every declared field is required |
| Default written on a struct field | `struct_field_default.grace` — `struct P { x: i64, y: i64 = 2 }` | `error[missing_field]` — the default is not applied |
| Functional struct update / spread | `spread_missing_field.grace` — `P { x: 5, ..base }` | `..base` parses but still `error[missing_field]` |
| `@derive(Default)` + spread | `derive_default_spread.grace` — `P { x: 5, ..P.default() }` | `error[missing_field]` |
| Default function parameter | `default_fn_param.grace` — `fn f(a: i64, b: i64 = 2)` called `f(1)` | `error[arity_mismatch]` |
| Call label as named argument | `named_arg_arity.grace` — `f(b: 2)` on 2-arg `f` | labels are positional; `error[arity_mismatch]` |
| Chosen form: `feature(segment, Shape { ... })` | `examples/sample.grace` | works — comptime field reflection |

Therefore `feature[T]` (C6) uses one shape struct per key combination: `lib`
ships the common `Shape*` shapes listed above, a node with a new key combination
needs a new shape struct, and new repo vocabulary that is not a string, string
array, `children` or `entrySymbol` field may need a new comptime branch in
`feature[T]` (it reflects `fields` / `gaps` / `dependsOn` as string arrays,
`children` as nested nodes, `entrySymbol` as the entry record, and every other
field as a string). The shape-name token is itself a floor cost: a catalog node
writes `ShapeWithEntrySymbolDependsOnChildren { ... }` where TS writes
`feature({ ... })` — the name repeats the keys below it; systematic and
unambiguous, but verbose. That is the floor: nesting is visible and there is no
imperative state-machine chain, yet parity with the TS record literal is not
claimed.

## Imperative builder (kept as escape hatch)

```grace
use lib.Builder

fn build() -> Builder {
    var b = Builder.new()
    b.statuses(["live", "wip"])
    b.label("live", "可用")
    b.area("storefront", "Storefront")
    b.node("home")
    b.status("live")
    b.entry("src/home.ts")
    b.expect("today's catch lists the fish in stock")
    b
}
```

`Builder` records declaration order for areas, nodes, children, fields,
labels and statuses; unknown fields go in verbatim via `field_raw` (valid
JSON supplied by the caller, or `string_array` / `depends_on` /
`entry_symbol` helpers). `canonical_json()` emits two-space indented JSON
with a trailing newline. It is unchanged and still compiles.

## Checks

```bash
bash conformance/run-grace.sh   # with GRACE=<abs path> or grace on PATH
```

The runner resolves the compiler from `$GRACE` or `PATH` and exits 2 with a
clear message when it is absent — it never fakes a pass. It runs the Tier1
fixtures through `src/conformance.grace`, regenerates
`examples/sample.json` byte-identically, builds the CLI and runs
`check`, `drift`, `render`, `list`, `flatten` over it.
