# Canonical map JSON — specification (version 1)

This document is the binding contract between every language package in this
repository. A `@gjuoun/domain-ts` feature map, a Python/Go/Rust/Grace builder,
and a conformance fixture all describe the same data in the same JSON shape.

## 1. Document shape

```json
{
  "version": 1,
  "map": {
    "<areaKey>": {
      "name": "<display name>",
      "nodes": {
        "<segment>": {
          "status": "<status>",
          "entry": "<path>" | { "file": "<path>", "symbol": "<symbol>" },
          "dependsOn": ["<flat-key>"],
          "expect": "<observable expectation>",
          "children": { "<segment>": { "...": "node" } }
        }
      }
    }
  },
  "labels": { "live": "可用" },
  "statuses": ["live", "wip", "stub"]
}
```

Top-level fields:

- `version` (number, required): exactly `1`.
- `map` (object, required): area key → area object. Member order is declaration order.
- `labels` (object string→string, optional, default `{}`): display labels used by render/query output.
- `statuses` (array of strings, optional): status vocabulary. When omitted, the
  vocabulary is the de-duplicated list of `status` values in flatten order.

Area object:

- `name` (string, optional): display name; default = the area key. When `name` is
  omitted (or is not a string) readers fall back to the area key.
- `nodes` (object, required): segment → node object. Member order is declaration order.

Node object:

- `status` (string, required). A non-string `status` is an invalid document:
  readers may either reject it while parsing, or coerce it like the TypeScript
  reference does (`String(status)`) when formatting gate problems / display
  output. Valid documents always carry a string `status`.
- `entry` (optional): a pointer — a string, or an object with `file` string and
  optional `symbol` string. Any other value counts as present unless it is
  "empty" (see §3). Entry paths are repo-relative; absolute paths and `..`
  components are out of contract (see §4).
- `dependsOn` (optional array of strings): flat keys this node depends on.
- `expect` (optional string): the observable expectation; in the check gate any
  JavaScript-falsy value counts as missing (see §3).
- `children` (optional object): segment → child node object, same shape as `nodes`.
- Every other field is repo vocabulary and is preserved verbatim. Readers must
  not drop unknown fields; the Tier1 gates ignore them (Tier2 render/query use them).

Order of object members matters: JSON readers MUST preserve the source member
order of `map`, each area's `nodes`, and each node's `children`. Go decoders
must not use an unordered map for nodes; Rust must enable `serde_json`'s
`preserve_order`. (Segments are non-numeric strings; numeric-looking keys that
JavaScript reorders are outside the contract.)

## 2. Flatten

A flat key is the area key and node path joined with `-`:
top-level node `home` in area `storefront` → `storefront-home`; its child
`filter` → `storefront-home-filter`.

Flatten emits one row per node in **depth-first declaration (pre-order) order**:

1. Iterate areas in `map` member order.
2. For each area, walk `nodes` in member order: emit the node, then recurse into
   its `children`.
3. For a node at path pieces `[areaKey, ...segments]`:
   - `key` = pieces joined with `-`
   - `area` = `areaKey`
   - `depth` = number of pieces (top-level node = 1, its child = 2, …)
   - `parent` = `areaKey` for a top-level node, otherwise the parent node's flat key

Duplicate flat keys are possible (for example area `a`, node `b-c`, and node
`b` with child `c` both flatten to `a-b-c`); flatten keeps both rows.

## 3. Tier1 check

`check` returns a list of problem strings. Strings are byte-identical to the
reference TypeScript implementation in `packages/ts/src/gates.ts`:

- `duplicate key: <key>` — a key already emitted by an earlier flatten row.
- `illegal status: <key> = <status>` — `status` is not in the status vocabulary
  (coerced to a string for the message, as TS `String(status)` does; a non-string
  `status` is an invalid document per §1).
- `missing entry: <key>` — `entry` is absent, `null`, `""`, or an empty array.
- `missing expect: <key>` — `expect` is any JavaScript-falsy value: absent,
  `null`, `""`, `0`, `false` (or `NaN`), matching `gates.ts`'s
  `if (!r.def.expect)`. Truthy values — non-empty strings, non-zero numbers,
  objects, arrays, `true` — count as present.
- `empty map: no nodes` — flatten produced zero rows.
- `dangling dependsOn: <key> -> <dep>` — a `dependsOn` target is not a key
  produced by flatten (dependsOn may point forward or backward).

Evaluation order (implementations should follow it; conformance compares the
sorted multiset so only the contents are normative):

1. For each flatten row in order: duplicate key, illegal status, missing entry,
   missing expect.
2. If there are zero rows: `empty map: no nodes`.
3. For each flatten row in order, for each `dependsOn` target in array order:
   `dangling dependsOn: <key> -> <dep>`.

Status vocabulary resolution: an explicit `statuses` array (or `--statuses`)
first; otherwise the de-duplicated `status` values in flatten order.

## 4. Tier1 drift

`drift(map, repo)` checks that every `entry` file exists under the repo root.

1. Resolve `repo`: a leading `~` (when followed by `/` or end of string) is
   replaced by the user's home directory; `repo` is otherwise used as given
   (relative paths resolve against the process working directory).
2. For each flatten row in order, extract the entry file:
   - `entry` is a string → that string;
   - `entry` is a non-null object with a string `file` property → `file`;
   - otherwise no file check.
3. If the extracted file string is empty/absent, skip it.
4. If `join(repo, file)` does not exist (file or directory), append
   `missing entry file: <key> -> <file>`.

Entry file paths are **repo-relative** — the contract assumes the path names a
location under `repo`. Absolute paths (`/…`) and paths containing `..`
components are out of contract: joining `file` onto `repo` is language
specific there (Node's `path.join` and Go's `filepath.Join` normalise `..`,
while raw Python `os.path.join` and Rust `Path::join` do not; absolute paths
differ in whether they replace or extend `repo`), so fixtures and maps must
not rely on how such paths resolve (such a document is unsupported, and may
check or escape outside the repo).

Only `entry` is checked. `api`, `test`, `checks`, and other fields are not.

## 5. Conformance fixtures (Tier1)

Fixtures live in `conformance/fixtures/`:

- `<name>.json` — a canonical map document (input).
- `<name>.expected.json` — the expected Tier1 results:
  ```json
  {
    "keys": ["<sorted unique flat keys>"],
    "flatten": [
      { "key": "...", "area": "...", "depth": 1, "parent": "..." }
    ],
    "check": ["<sorted problem strings>"],
    "drift": ["<sorted problem strings>"]
  }
  ```
- `<name>.repo/` — optional drift repository directory. When absent, drift runs
  against an empty directory. Entry paths in `<name>.json` are relative to it.

Comparison rules for every language runner:

- `flatten` must equal the expected array exactly, in order.
- `keys` must equal the sorted unique set of flattened keys.
- `check` and `drift` are compared as sorted arrays of the returned problem
  strings (duplicates preserved).

## 6. Tier 2 (planned, not required by Tier 1 conformance)

Render, query, search, and list operate over the same canonical document. They
are implemented language-natively (text formatting stays out of the Tier 1
contract). The TypeScript CLI is the reference; `domain-ts` reads either a
`.ts` map module or a canonical `.json` document via `--map`, and exports a
map with `export [--out <path>]`.

Tier 2 is not fixture-gated here: there is no cross-language Tier 2 conformance
suite. Per-language coverage and its gaps (render/list implemented in
TS/Python/Go/Rust and Grace per package README; query/search and export are
TypeScript-only so far) are listed in the root `README.md` parity matrix.
