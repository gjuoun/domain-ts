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

`examples/sample.grace` builds the map as a `MapDoc` struct literal whose
areas contain one `node(segment, [fields...])` call per feature, with
children nested inline (the form closest to the TypeScript `fish-shop.ts`
`feature({ ... children: { ... } })` example):

```grace
use lib.{MapDoc, area, node, label, status, does, entry, depends_on, expect, children}

fn build() -> MapDoc {
    MapDoc {
        statuses: ["live", "wip"],
        labels: [label("live", "可用")],
        areas: [
            area("storefront", "Storefront", [
                node("catalog", [
                    status("live"),
                    does("browse every fish"),
                    entry("src/catalog.ts"),
                    depends_on(["storefront-home"]),
                    expect("an empty filter result shows the empty state"),
                    children([
                        node("filter", [
                            status("live"),
                            does("narrows the catalog"),
                            entry("src/filter.ts"),
                            expect("choosing salmon keeps only salmon"),
                        ]),
                    ]),
                ]),
            ]),
        ],
    }
}
```

Named field builders: `status`, `does`, `expect`, `entry`, `entry_symbol`,
`depends_on`, `fields`, `string_array(name, items)`, `field(name, value)`,
`field_raw(name, json)`, `children([nodes...])`. Node fields are emitted in
the order they are listed; `MapDoc` emits `version`, `map`, `statuses`
(derived from node statuses in flatten order when empty) and `labels`.

### Grace floor note (forms probed on grace 0.5.7)

The task bar is `fish-shop.ts`: one record/struct literal per node with
optional keys omitted and nested `children` inline. Grace cannot express that
exact form; the forms probed with the compiler were:

| Form | Probe | Result |
|---|---|---|
| Struct literal with omitted optional fields | `P { x: 1, y: 2 }` on 3-field `P` | `error[missing_field]` — every field is required |
| Struct literal default field value | `struct P { x: i64, y: i64 = 2 }` | `error[missing_field]` — defaults are not supported |
| Functional struct update / spread | `P { x: 5, ..base }` | `..base` parses but still `error[missing_field]` |
| Named call arguments | `f(b: 2, a: 1)` / `f(zzz: 1, qqq: 2)` | labels parse but are positional; arbitrary labels are ignored |
| Default parameter values | `fn f(a: i64, b: i64 = 2)` | `error[arity_mismatch]` at `f(1)` |
| Nested calls / declarative field list | `node("catalog", [status("live"), children([...])])` | works (chosen form) |

So Grace has no optional-key record literal, no default arguments and no
struct spread. The chosen form keeps every node in a single `node(...)` call
with nested `children([...])` visible, omits optional fields by not listing
them, and preserves declaration order — but each field is a named builder call
inside the list rather than a `key: value` literal. That is the floor: nesting
is visible and there is no imperative state-machine chain, yet parity with the
TS record literal is not claimed.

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
