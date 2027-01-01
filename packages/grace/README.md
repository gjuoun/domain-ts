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

## Native builder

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
with a trailing newline.

## Checks

```bash
bash conformance/run-grace.sh   # with GRACE=<abs path> or grace on PATH
```

The runner resolves the compiler from `$GRACE` or `PATH` and exits 2 with a
clear message when it is absent — it never fakes a pass. It runs the Tier1
fixtures through `src/conformance.grace`, regenerates
`examples/sample.json` byte-identically, builds the CLI and runs
`check`, `drift`, `render`, `list`, `flatten` over it.
