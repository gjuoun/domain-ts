#!/usr/bin/env bash
# Compiles and runs every candidate probe on the full fish-shop slice, diffs each
# output against fish-shop.slice.json (generated from packages/ts/examples/fish-shop.ts),
# checks capability probes, and asserts must-fail probes are rejected with the
# expected grace 0.5.7 diagnostic.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG="$(cd "$HERE/.." && pwd)"
cd "$PKG"

find_grace() {
    if [ -n "${GRACE:-}" ]; then
        if [ -x "$GRACE" ]; then printf '%s\n' "$GRACE"; return 0; fi
        if command -v "$GRACE" >/dev/null 2>&1; then command -v "$GRACE"; return 0; fi
        echo "grace compiler not found: GRACE=$GRACE is not executable" >&2
        exit 2
    fi
    if command -v grace >/dev/null 2>&1; then command -v grace; return 0; fi
    echo "grace compiler not found: set GRACE=/abs/path/to/grace or put grace on PATH" >&2
    exit 2
}

GRACE_BIN="$(find_grace)"
echo "grace compiler: $GRACE_BIN ($("$GRACE_BIN" --version 2>/dev/null || echo unknown))"

GOLDEN="$PKG/probes/fish-shop.slice.json"
[ -f "$GOLDEN" ] || { echo "FAIL: missing golden $GOLDEN" >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/domain-ts-grace-probes.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
export GRACE_CACHE_DIR="$TMP/cache"
mkdir -p "$GRACE_CACHE_DIR"

CANDIDATES=(
    c1_struct_literal
    c2_builder_chain
    c3_closure_block
    c4_effect_block
    c5_tuple_pairs
    c6_generic_shapes
)

count=0
for name in "${CANDIDATES[@]}"; do
    src="probes/${name}.grace"
    bin="$TMP/${name}"
    blog="$TMP/${name}.build.log"
    echo "== candidate: ${name} =="
    if ! "$GRACE_BIN" build "$src" -o "$bin" >"$blog" 2>&1; then
        cat "$blog" >&2
        echo "FAIL: candidate ${name} did not compile" >&2
        exit 1
    fi
    if ! "$bin" >"$TMP/${name}.out" 2>"$TMP/${name}.err"; then
        cat "$TMP/${name}.err" >&2
        echo "FAIL: candidate ${name} exited non-zero" >&2
        exit 1
    fi
    if ! diff -u "$GOLDEN" "$TMP/${name}.out" >"$TMP/${name}.diff"; then
        cat "$TMP/${name}.diff" >&2
        echo "FAIL: candidate ${name} output differs from fish-shop slice golden" >&2
        exit 1
    fi
    echo "ok: ${name} compiled; output matches fish-shop.slice.json"
    count=$((count + 1))
done

FEATURES=(
    "named_args_positional:21|21"
    "spread_all_fields_present:52"
    "struct_shorthand:13"
    "comptime_forms:42:12"
)
fcount=0
for spec in "${FEATURES[@]}"; do
    name="${spec%%:*}"
    want="${spec#*:}"
    want="${want//|/$'\n'}"
    src="probes/features/${name}.grace"
    bin="$TMP/feat_${name}"
    echo "== feature: ${name} =="
    if ! "$GRACE_BIN" build "$src" -o "$bin" >"$TMP/feat_${name}.build.log" 2>&1; then
        cat "$TMP/feat_${name}.build.log" >&2
        echo "FAIL: feature probe ${name} did not compile" >&2
        exit 1
    fi
    got="$("$bin" 2>"$TMP/feat_${name}.err")"
    if [ "$got" != "$want" ]; then
        echo "FAIL: feature probe ${name} printed [$got], expected [$want]" >&2
        exit 1
    fi
    echo "ok: feature ${name} printed expected output"
    fcount=$((fcount + 1))
done

MUST_FAIL=(
    "missing_field:missing_field"
    "unknown_field:unknown_field"
    "struct_field_default:missing_field"
    "spread_missing_field:missing_field"
    "derive_default_spread:missing_field"
    "default_fn_param:arity_mismatch"
    "named_arg_arity:arity_mismatch"
    "effect_handler_take:cannot_move_borrowed"
    "closure_effect_scope:unhandled_effect"
)
mcount=0
for spec in "${MUST_FAIL[@]}"; do
    name="${spec%%:*}"
    code="${spec#*:}"
    src="probes/must_fail/${name}.grace"
    log="$TMP/mf_${name}.log"
    echo "== must-fail: ${name} =="
    if "$GRACE_BIN" build "$src" -o "$TMP/mf_${name}" >"$log" 2>&1; then
        echo "FAIL: must-fail probe ${name} compiled" >&2
        exit 1
    fi
    if ! grep -q "error\[${code}\]" "$log"; then
        cat "$log" >&2
        echo "FAIL: must-fail probe ${name} did not report error[${code}]" >&2
        exit 1
    fi
    head -1 "$log"
    echo "ok: must-fail ${name} rejected with error[${code}]"
    mcount=$((mcount + 1))
done

echo "ok: ${count} candidate probes compile"
echo "ok: ${fcount} feature probes passed"
echo "ok: ${mcount} must-fail probes rejected"
