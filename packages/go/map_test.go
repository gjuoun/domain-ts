package domaints

import (
	"reflect"
	"testing"
)

func TestMapLiteralEmitsCanonicalDocument(t *testing.T) {
	m := Map{
		Statuses: []string{"live", "wip"},
		Labels: []Label{
			{Status: "live", Text: "可用"},
			{Status: "wip", Text: "进行中"},
		},
		Areas: []Area{
			{
				Key:  "gateway",
				Name: "Gateway",
				Nodes: []Node{
					{
						Key:    "http-api",
						Status: "live",
						Does:   "accepts jobs over HTTP",
						Entry:  File("src/http.ts"),
						Expect: "a bad payload is rejected",
					},
					{
						Key:       "serve-cmd",
						Status:    "wip",
						Does:      "starts the gateway",
						Entry:     Symbol("src/cli.ts", "serve"),
						DependsOn: []string{"gateway-http-api"},
						Expect:    "serve answers GET /health",
						Extra:     []Field{{Key: "api", Value: "GET /health"}},
						Children: []Node{
							{
								Key:    "flag",
								Status: "live",
								Entry:  File("src/cli.ts"),
								Expect: "--repo is accepted",
							},
						},
					},
				},
			},
		},
	}
	data, err := m.CanonicalJSON()
	if err != nil {
		t.Fatal(err)
	}
	doc, err := Parse(data)
	if err != nil {
		t.Fatalf("reparse map literal output: %v\n%s", err, data)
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
		t.Fatalf("http-api field order = %v", got)
	}
	if got := rows[1].Node.Keys(); !reflect.DeepEqual(got, []string{"status", "does", "entry", "dependsOn", "expect", "children", "api"}) {
		t.Fatalf("serve-cmd field order = %v", got)
	}
	if got := doc.Check(); len(got) != 0 {
		t.Fatalf("map literal doc check = %v", got)
	}
}
