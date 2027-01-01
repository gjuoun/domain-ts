#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# conformance/run-all.sh — Tier 1 conformance + native tests + fmt/lint for
# every available language.
#
# Required languages: ts, py, go, rust. A missing runner or any failing
# command (set -e) exits non-zero immediately.
# Optional language: grace (egoist/grace compiler). When GRACE is unset or no
# grace executable can be found the grace runner is SKIPped — never reported
# as a pass, exit 0.
#
# Each conformance/run-<lang>.sh runs that language's Tier 1 fixtures, native
# tests and fmt/lint (run-ts.sh: bun test + tsc; run-py.sh: unittest; run-go.sh:
# gofmt + vet + test; run-rust.sh: cargo test; run-grace.sh: grace conformance).
# run-all.sh only adds what those runners do not cover: cargo clippy -D warnings.

REQUIRED_LANGS=(ts py go rust)

# Discover runners under conformance/run-*.sh (never run-all.sh itself).
shopt -s nullglob
raw_runners=(conformance/run-*.sh)
shopt -u nullglob
discovered=()
for r in "${raw_runners[@]}"; do
	[ "$r" = "conformance/run-all.sh" ] && continue
	discovered+=("$r")
done

runner_present() {
	local wanted="conformance/run-$1.sh"
	local r
	for r in "${discovered[@]}"; do
		[ "$r" = "$wanted" ] && return 0
	done
	return 1
}

for lang in "${REQUIRED_LANGS[@]}"; do
	if ! runner_present "$lang"; then
		echo "FAIL: required conformance runner missing: conformance/run-$lang.sh" >&2
		exit 1
	fi
done

required_run=0
for lang in "${REQUIRED_LANGS[@]}"; do
	runner="conformance/run-$lang.sh"
	echo "== $runner =="
	bash "$runner"
	echo "ok: $runner"
	required_run=$((required_run + 1))
done

# Any additional discovered runner (not one of the known languages) is
# treated as required too, so discovery never silently drops a runner.
for runner in "${discovered[@]}"; do
	case "$runner" in
		conformance/run-all.sh|conformance/run-ts.sh|conformance/run-py.sh|conformance/run-go.sh|conformance/run-rust.sh|conformance/run-grace.sh) ;;
		*)
			echo "== $runner =="
			bash "$runner"
			echo "ok: $runner"
			required_run=$((required_run + 1))
			;;
	esac
done

# --- Grace is optional: SKIP when GRACE is unset/no compiler and no grace on PATH ---
grace_bin=""
if [ -n "${GRACE:-}" ]; then
	if [ -x "$GRACE" ]; then
		grace_bin="$GRACE"
	elif command -v "$GRACE" >/dev/null 2>&1; then
		grace_bin="$(command -v "$GRACE")"
	fi
elif command -v grace >/dev/null 2>&1; then
	grace_bin="$(command -v grace)"
fi

skipped=0
if ! runner_present grace; then
	echo "SKIP: conformance/run-grace.sh (runner not present; optional language)"
	skipped=$((skipped + 1))
elif [ -z "$grace_bin" ]; then
	if [ -n "${GRACE:-}" ]; then
		echo "SKIP: conformance/run-grace.sh (GRACE=$GRACE is not an executable; optional language)"
	else
		echo "SKIP: conformance/run-grace.sh (GRACE unset / no grace binary; optional language)"
	fi
	skipped=$((skipped + 1))
else
	echo "== conformance/run-grace.sh =="
	GRACE="$grace_bin" bash conformance/run-grace.sh
	echo "ok: conformance/run-grace.sh"
fi

# --- fmt/lint not already covered by the per-language runners ---------------
echo "== fmt/lint not already run by run-*.sh =="

# TS (bun test + tsc), py (unittest), go (gofmt + vet + test) and rust
# (cargo test) run inside their conformance/run-<lang>.sh above. Only rust
# clippy is added here.
if command -v cargo >/dev/null 2>&1; then
	export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-/tmp/domain-ts-ms1-target-$(basename "$ROOT")}"
	echo "-- rust: cargo clippy -- -D warnings --"
	cargo clippy --manifest-path packages/rust/Cargo.toml -- -D warnings
else
	echo "SKIP: rust clippy (cargo not found)"
	skipped=$((skipped + 1))
fi

echo "ok: conformance/run-all.sh passed ($required_run required runner(s), $skipped skipped)"
