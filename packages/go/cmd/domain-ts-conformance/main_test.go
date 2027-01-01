package main

import (
	"bytes"
	"strings"
	"testing"
)

func TestFixturesMatchExpected(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run("../../../../conformance/fixtures", &stdout, &stderr)
	if code != 0 {
		t.Fatalf("conformance failed (code %d):\n%s", code, stderr.String())
	}
	if !strings.Contains(stdout.String(), "Go Tier1 fixtures match expected") {
		t.Fatalf("missing summary line:\n%s", stdout.String())
	}
}
