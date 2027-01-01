#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "== Go Tier1 conformance =="
(cd packages/go && go run ./cmd/domain-ts-conformance --fixtures ../../conformance/fixtures)

echo "== packages/go: example builder regenerates sample.json byte-identically =="
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
(cd packages/go && go run ./examples/sample > "$TMP/sample.json")
diff -u packages/go/examples/sample.json "$TMP/sample.json"

echo "== packages/go: CLI check/drift on sample.json =="
(cd packages/go && go build -o "$TMP/domain-ts" ./cmd/domain-ts)
"$TMP/domain-ts" check --map packages/go/examples/sample.json
"$TMP/domain-ts" drift --map packages/go/examples/sample.json --repo packages/go/examples/sample.repo
"$TMP/domain-ts" render --map packages/go/examples/sample.json > /dev/null
"$TMP/domain-ts" list --map packages/go/examples/sample.json > /dev/null
echo "ok: sample.json passes CLI check, drift, render, list"

echo "== packages/go: gofmt, go vet, go test =="
(cd packages/go && test -z "$(gofmt -l .)" && go vet ./... && go test ./...)

echo "ok: conformance/run-go.sh passed"
