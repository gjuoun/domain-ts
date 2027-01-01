package domaints

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
)

func fixturePath(t *testing.T, name string) string {
	t.Helper()
	return filepath.Join("..", "..", "conformance", "fixtures", name)
}

func parseFixture(t *testing.T, name string) *Document {
	t.Helper()
	data, err := os.ReadFile(fixturePath(t, name))
	if err != nil {
		t.Fatalf("read fixture %s: %v", name, err)
	}
	doc, err := Parse(data)
	if err != nil {
		t.Fatalf("parse fixture %s: %v", name, err)
	}
	return doc
}

func TestFlattenPreservesDeclarationOrder(t *testing.T) {
	doc := parseFixture(t, "order.json")
	rows := doc.Flatten()
	got := make([]string, len(rows))
	for i, row := range rows {
		got[i] = row.Key
	}
	want := []string{
		"zeta-second",
		"zeta-first",
		"zeta-first-b",
		"zeta-first-b-deep",
		"zeta-first-a",
		"alpha-only",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("flatten order = %v, want %v", got, want)
	}
	if rows[0].Parent != "zeta" || rows[0].Depth != 1 || rows[0].Area != "zeta" {
		t.Fatalf("unexpected top-level row: %+v", rows[0])
	}
	if rows[3].Parent != "zeta-first-b" || rows[3].Depth != 3 {
		t.Fatalf("unexpected deep row: %+v", rows[3])
	}
}

func TestFlattenKeepsDuplicateKeys(t *testing.T) {
	doc := parseFixture(t, "problems.json")
	rows := doc.Flatten()
	if len(rows) != 6 {
		t.Fatalf("rows = %d, want 6", len(rows))
	}
	if rows[1].Key != "alpha-node-sub" || rows[1].Depth != 2 || rows[2].Key != "alpha-node-sub" || rows[2].Depth != 1 {
		t.Fatalf("duplicate rows not preserved: %+v %+v", rows[1], rows[2])
	}
}

func TestCheckProblemStringsExactOrder(t *testing.T) {
	doc := parseFixture(t, "problems.json")
	got := doc.Check()
	want := []string{
		"duplicate key: alpha-node-sub",
		"illegal status: alpha-node-sub = bogus",
		"missing expect: alpha-node-sub",
		"missing entry: alpha-broken",
		"missing expect: alpha-broken",
		"missing entry: alpha-noentry",
		"dangling dependsOn: alpha-dep -> alpha-ghost",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("check = %#v, want %#v", got, want)
	}
}

func TestCheckEmptyAndStatusVocabulary(t *testing.T) {
	empty, err := Parse([]byte(`{"version":1,"map":{}}`))
	if err != nil {
		t.Fatal(err)
	}
	if got := empty.Check(); !reflect.DeepEqual(got, []string{"empty map: no nodes"}) {
		t.Fatalf("empty check = %v", got)
	}

	derived, err := Parse([]byte(`{"version":1,"map":{"a":{"name":"A","nodes":{"n":{"status":"live","entry":"x","expect":"e","dependsOn":["a-n"]}}}}}`))
	if err != nil {
		t.Fatal(err)
	}
	if got := derived.Statuses(); !reflect.DeepEqual(got, []string{"live"}) {
		t.Fatalf("derived statuses = %v", got)
	}
	if got := derived.Check(); len(got) != 0 {
		t.Fatalf("self dependsOn should pass, got %v", got)
	}
	override := derived.CheckWithStatuses([]string{"wip"})
	if !reflect.DeepEqual(override, []string{"illegal status: a-n = live"}) {
		t.Fatalf("override check = %v", override)
	}
}

func TestCheckNonArrayDependsOn(t *testing.T) {
	doc, err := Parse([]byte(`{"version":1,"map":{"a":{"name":"A","nodes":{"n":{"status":"live","entry":"x","expect":"e","dependsOn":"ab"},"m":{"status":"live","entry":"x","expect":"e","dependsOn":7},"z":{"status":"live","entry":"x","expect":"e","dependsOn":null}}}}}`))
	if err != nil {
		t.Fatal(err)
	}
	got := doc.Check()
	want := []string{
		"dangling dependsOn: a-n -> a",
		"dangling dependsOn: a-n -> b",
		"dangling dependsOn: a-m -> 7",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("check non-array dependsOn = %#v, want %#v", got, want)
	}
}

func TestDriftFixtureAndTilde(t *testing.T) {
	doc := parseFixture(t, "drift.json")
	repo := fixturePath(t, "drift.repo")
	got := doc.Drift(repo)
	want := []string{
		"missing entry file: gateway-missing -> src/gone.ts",
		"missing entry file: gateway-missing-symbol -> src/gone-symbol.ts",
		"missing entry file: gateway-parent-child -> src/child-gone.ts",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("drift = %#v, want %#v", got, want)
	}

	home := t.TempDir()
	t.Setenv("HOME", home)
	if err := os.MkdirAll(filepath.Join(home, "src"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(home, "src", "a.ts"), []byte("ok\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	tilded, err := Parse([]byte(`{"version":1,"map":{"a":{"nodes":{"n":{"status":"live","entry":"src/a.ts","expect":"e"}}}},"statuses":["live"]}`))
	if err != nil {
		t.Fatal(err)
	}
	if got := tilded.Drift("~"); len(got) != 0 {
		t.Fatalf("tilde drift = %v", got)
	}
	if err := os.Remove(filepath.Join(home, "src", "a.ts")); err != nil {
		t.Fatal(err)
	}
	if got := tilded.Drift("~"); !reflect.DeepEqual(got, []string{"missing entry file: a-n -> src/a.ts"}) {
		t.Fatalf("tilde drift missing = %v", got)
	}
}

func TestCanonicalJSONRoundTripPreservesOrderAndUnknownFields(t *testing.T) {
	doc := parseFixture(t, "valid.json")
	data, err := doc.CanonicalJSON()
	if err != nil {
		t.Fatal(err)
	}
	again, err := Parse(data)
	if err != nil {
		t.Fatalf("reparse: %v\n%s", err, data)
	}
	data2, err := again.CanonicalJSON()
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(data, data2) {
		t.Fatalf("canonical JSON not stable:\n%s\n---\n%s", data, data2)
	}
	if got := doc.Root().Keys(); !reflect.DeepEqual(got, []string{"version", "map", "labels", "statuses"}) {
		t.Fatalf("root member order = %v", got)
	}
	if !strings.Contains(string(data), `"fields": [`) || !strings.Contains(string(data), `"fish"`) {
		t.Fatalf("unknown field dropped:\n%s", data)
	}
	rows := again.Flatten()
	if rows[0].Key != "storefront-home" || rows[1].Key != "storefront-catalog" || rows[2].Key != "storefront-catalog-filter" {
		t.Fatalf("order changed after round-trip: %v", rows)
	}
	if doc.Check() != nil && len(doc.Check()) != 0 {
		t.Fatalf("valid fixture check = %v", doc.Check())
	}
}

func TestObjectSetPreservesPosition(t *testing.T) {
	obj := NewObject()
	obj.Set("a", 1).Set("b", 2).Set("a", 3)
	if got := obj.Keys(); !reflect.DeepEqual(got, []string{"a", "b"}) {
		t.Fatalf("keys = %v", got)
	}
	v, _ := obj.Get("a")
	if f, _ := numberFloat(v); f != 3 {
		t.Fatalf("a = %v, want 3", v)
	}
	encoded, err := json.Marshal(obj)
	if err != nil {
		t.Fatal(err)
	}
	if string(encoded) != `{"a":3,"b":2}` {
		t.Fatalf("encoded = %s", encoded)
	}
}

func TestParseValidationErrors(t *testing.T) {
	cases := []struct {
		input string
		want  string
	}{
		{`[]`, "document must be an object"},
		{`{"version":2,"map":{}}`, "unsupported version 2"},
		{`{"version":1,"map":[]}`, "map must be an object"},
		{`{"version":1,"map":{"a":[]}}`, "area a must be an object"},
		{`{"version":1,"map":{"a":{"nodes":[]}}}`, "map.a.nodes must be an object"},
		{`{"version":1,"map":{"a":{"nodes":{"n":{"status":"live","children":[]}}}}}`, "map.a.nodes.n.children must be an object"},
		{`{"version":1,"map":{},"labels":[]}`, "labels must be an object"},
		{`{"version":1,"map":{},"statuses":["live",1]}`, "statuses must be an array of strings"},
		{`{"version":1,"map":{}`, "unexpected end of JSON input"},
	}
	for _, tc := range cases {
		_, err := Parse([]byte(tc.input))
		if err == nil {
			t.Fatalf("Parse(%s) succeeded, want error containing %q", tc.input, tc.want)
		}
		if !strings.Contains(err.Error(), tc.want) {
			t.Fatalf("Parse(%s) error = %q, want substring %q", tc.input, err, tc.want)
		}
	}
}

func TestBuilderEmitsCanonicalDocument(t *testing.T) {
	b := NewBuilder()
	b.Label("live", "可用")
	b.Area("gateway", "Gateway").
		Node("http-api", NewNode().
			Status("live").
			Does("accepts jobs over HTTP").
			Entry("src/http.ts").
			Expect("a bad payload is rejected")).
		Node("serve-cmd", NewNode().
			Status("wip").
			Does("starts the gateway").
			EntrySymbol("src/cli.ts", "serve").
			DependsOn("gateway-http-api").
			Field("api", "GET /health").
			Expect("serve answers GET /health").
			Child("flag", NewNode().
				Status("live").
				Entry("src/cli.ts").
				Expect("--repo is accepted")))

	data, err := b.CanonicalJSON()
	if err != nil {
		t.Fatal(err)
	}
	data2, err := b.CanonicalJSON()
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(data, data2) {
		t.Fatalf("builder output not deterministic")
	}
	doc, err := Parse(data)
	if err != nil {
		t.Fatalf("reparse builder output: %v\n%s", err, data)
	}
	if got := doc.Root().Keys(); !reflect.DeepEqual(got, []string{"version", "map", "statuses", "labels"}) {
		t.Fatalf("root keys = %v", got)
	}
	if got := doc.Statuses(); !reflect.DeepEqual(got, []string{"live", "wip"}) {
		t.Fatalf("statuses = %v", got)
	}
	if label, ok := doc.Label("live"); !ok || label != "可用" {
		t.Fatalf("label = %q %v", label, ok)
	}
	rows := doc.Flatten()
	var keys []string
	for _, row := range rows {
		keys = append(keys, row.Key)
	}
	if !reflect.DeepEqual(keys, []string{"gateway-http-api", "gateway-serve-cmd", "gateway-serve-cmd-flag"}) {
		t.Fatalf("flatten keys = %v", keys)
	}
	if got := rows[0].Node.Keys(); !reflect.DeepEqual(got, []string{"status", "does", "entry", "expect"}) {
		t.Fatalf("field order = %v", got)
	}
	if got := rows[1].Node.Keys(); !reflect.DeepEqual(got, []string{"status", "does", "entry", "dependsOn", "api", "expect", "children"}) {
		t.Fatalf("serve-cmd field order = %v", got)
	}
	if got := doc.Check(); len(got) != 0 {
		t.Fatalf("builder doc check = %v", got)
	}
	repo := t.TempDir()
	if err := os.MkdirAll(filepath.Join(repo, "src"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(repo, "src", "http.ts"), []byte("x\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if got := doc.Drift(repo); !reflect.DeepEqual(got, []string{"missing entry file: gateway-serve-cmd -> src/cli.ts", "missing entry file: gateway-serve-cmd-flag -> src/cli.ts"}) {
		t.Fatalf("builder drift = %v", got)
	}
}

func TestRenderMatchesReferenceOutput(t *testing.T) {
	input := `{
  "version": 1,
  "map": {
    "controls": {
      "name": "Controls",
      "nodes": {
        "button": {
          "status": "live",
          "does": "the primary action button",
          "entry": {"file": "src/Button.ts", "symbol": "Button"},
          "look": ["type-scale"],
          "states": [{"event": "hover", "state": "hovered"}],
          "expect": "a disabled button does not fire click",
          "children": {
            "icon": {
              "status": "stub",
              "does": "leading icon slot",
              "entry": {"file": "src/Button.ts", "symbol": "ButtonIcon"},
              "expect": "with no icon the label stays centered"
            }
          },
          "tag": "core"
        }
      }
    }
  },
  "labels": {"live": "可用"},
  "statuses": ["live", "stub"]
}`
	doc, err := Parse([]byte(input))
	if err != nil {
		t.Fatal(err)
	}
	want := strings.Join([]string{
		"# feature map (generated — do not edit)",
		"",
		"## controls — Controls",
		"",
		"- `controls-button` [可用]",
		"  - does: the primary action button",
		"  - entry: src/Button.ts#Button",
		"  - look: type-scale",
		"  - states:",
		"    - event: hover · state: hovered",
		"  - expect: a disabled button does not fire click",
		"  - tag: core",
		"  - `controls-button-icon` [stub]",
		"    - does: leading icon slot",
		"    - entry: src/Button.ts#ButtonIcon",
		"    - expect: with no icon the label stays centered",
	}, "\n")
	if got := doc.Render(); got != want {
		t.Fatalf("render mismatch:\n--- got ---\n%s\n--- want ---\n%s", got, want)
	}
}

func TestListSummaryAndStatusFilter(t *testing.T) {
	input := `{"version":1,"map":{"a":{"name":"A","nodes":{"one":{"status":"live","does":"first action","entry":"x","expect":"fallback"},"two":{"status":"wip","entry":"y","expect":"only expectation"}}}},"labels":{"live":"可用"},"statuses":["live","wip"]}`
	doc, err := Parse([]byte(input))
	if err != nil {
		t.Fatal(err)
	}
	wantAll := []string{
		"a-one [可用] — first action",
		"a-two [wip] — only expectation",
	}
	if got := doc.List(""); !reflect.DeepEqual(got, wantAll) {
		t.Fatalf("list = %#v, want %#v", got, wantAll)
	}
	if got := doc.List("wip"); !reflect.DeepEqual(got, []string{"a-two [wip] — only expectation"}) {
		t.Fatalf("filtered list = %v", got)
	}
	long := strings.Repeat("x", 130)
	if got := oneLine(long, 120); len([]rune(got)) != 120 || !strings.HasSuffix(got, "…") {
		t.Fatalf("oneLine length = %d, got %q", len([]rune(got)), got)
	}
}

func TestRunCLI(t *testing.T) {
	dir := t.TempDir()
	mapPath := filepath.Join(dir, "map.json")
	if err := os.WriteFile(mapPath, []byte(`{"version":1,"map":{"a":{"name":"A","nodes":{"one":{"status":"live","does":"first action","entry":"src/a.ts","expect":"works"}}}},"labels":{"live":"可用"},"statuses":["live"]}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(dir, "repo", "src"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "repo", "src", "a.ts"), []byte("x\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	var out, errOut bytes.Buffer
	if code := RunCLI([]string{"check", "--map", mapPath}, &out, &errOut); code != 0 || !strings.HasPrefix(out.String(), "ok: 1 nodes, 1 areas") {
		t.Fatalf("check code=%d out=%q err=%q", code, out.String(), errOut.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"drift", "--map", mapPath, "--repo", filepath.Join(dir, "repo")}, &out, &errOut); code != 0 || !strings.Contains(out.String(), "every pointer still resolves") {
		t.Fatalf("drift code=%d out=%q err=%q", code, out.String(), errOut.String())
	}
	out.Reset()
	if code := RunCLI([]string{"render", "--map", mapPath}, &out, &errOut); code != 0 || !strings.Contains(out.String(), "## a — A") {
		t.Fatalf("render code=%d out=%q", code, out.String())
	}
	out.Reset()
	if code := RunCLI([]string{"list", "--map", mapPath}, &out, &errOut); code != 0 || strings.TrimSpace(out.String()) != "a-one [可用] — first action" {
		t.Fatalf("list code=%d out=%q", code, out.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"check", "--map", mapPath, "--statuses", "wip"}, &out, &errOut); code != 1 || !strings.Contains(errOut.String(), "problem: illegal status: a-one = live") {
		t.Fatalf("statuses override code=%d err=%q", code, errOut.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"check", "--map", filepath.Join(dir, "missing.json")}, &out, &errOut); code != 1 || !strings.Contains(errOut.String(), "map not found") {
		t.Fatalf("missing map code=%d err=%q", code, errOut.String())
	}
	badPath := filepath.Join(dir, "bad.json")
	if err := os.WriteFile(badPath, []byte(`{"version":2,"map":{}}`), 0o644); err != nil {
		t.Fatal(err)
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"check", "--map", badPath}, &out, &errOut); code != 1 || !strings.Contains(errOut.String(), "invalid canonical map") {
		t.Fatalf("bad map code=%d err=%q", code, errOut.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"bogus"}, &out, &errOut); code != 1 || !strings.Contains(errOut.String(), "unknown subcommand: bogus") {
		t.Fatalf("unknown subcommand code=%d err=%q", code, errOut.String())
	}
	out.Reset()
	if code := RunCLI([]string{"--help"}, &out, &errOut); code != 0 || !strings.Contains(out.String(), "usage: domain-ts") {
		t.Fatalf("help code=%d out=%q", code, out.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"--version"}, &out, &errOut); code != 0 || strings.TrimSpace(out.String()) != Version || errOut.Len() != 0 {
		t.Fatalf("version code=%d out=%q err=%q", code, out.String(), errOut.String())
	}
	out.Reset()
	errOut.Reset()
	if code := RunCLI([]string{"-v"}, &out, &errOut); code != 0 || strings.TrimSpace(out.String()) != Version || errOut.Len() != 0 {
		t.Fatalf("-v code=%d out=%q err=%q", code, out.String(), errOut.String())
	}
}

func TestCheckedInSampleDocument(t *testing.T) {
	data, err := os.ReadFile(filepath.Join("examples", "sample.json"))
	if err != nil {
		t.Fatal(err)
	}
	doc, err := Parse(data)
	if err != nil {
		t.Fatalf("parse sample.json: %v", err)
	}
	if got := doc.Check(); len(got) != 0 {
		t.Fatalf("sample check = %v", got)
	}
	if got := doc.Drift(filepath.Join("examples", "sample.repo")); len(got) != 0 {
		t.Fatalf("sample drift = %v", got)
	}
}
