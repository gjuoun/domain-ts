#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "== TS Tier1 conformance =="
bun run conformance/run-ts.ts

echo "== packages/ts: bun test =="
(cd packages/ts && bun test)

echo "== packages/ts: bunx tsc --noEmit =="
(cd packages/ts && bunx tsc --noEmit)

echo "ok: conformance/run-ts.sh passed"
