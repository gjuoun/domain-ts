// Command sample is the native Go authoring example: it writes the feature map
// as a nested Go literal and emits the canonical JSON document on stdout (or
// to -out).
package main

import (
	"flag"
	"fmt"
	"os"

	domaints "github.com/gjuoun/domain-ts/packages/go"
)

func build() (*domaints.Document, error) {
	return domaints.Map{
		Statuses: []string{"live", "wip", "stub"},
		Labels: []domaints.Label{
			{Status: "live", Text: "可用"},
			{Status: "wip", Text: "进行中"},
			{Status: "stub", Text: "占位"},
		},
		Areas: []domaints.Area{
			{
				Key:  "storefront",
				Name: "Storefront",
				Nodes: []domaints.Node{
					{
						Key:    "home",
						Status: "live",
						Does:   "landing page",
						Entry:  domaints.File("src/home.ts"),
						Expect: "the landing page renders",
					},
					{
						Key:       "catalog",
						Status:    "live",
						Does:      "browse every fish",
						Entry:     domaints.Symbol("src/catalog.ts", "Catalog"),
						DependsOn: []string{"storefront-home"},
						Expect:    "an empty filter result shows the empty state",
						Children: []domaints.Node{
							{
								Key:       "filter",
								Status:    "live",
								Does:      "narrows the catalog",
								Entry:     domaints.File("src/filter.ts"),
								DependsOn: []string{"storefront-catalog"},
								Expect:    "choosing salmon keeps only salmon",
							},
							{
								Key:       "sort",
								Status:    "wip",
								Does:      "orders the grid",
								Entry:     domaints.File("src/sort.ts"),
								DependsOn: []string{"storefront-catalog-filter"},
								Expect:    "switching sort reorders the grid",
							},
						},
					},
					{
						Key:    "promo",
						Status: "stub",
						Does:   "seasonal banner",
						Entry:  domaints.File("src/promo.ts"),
						Expect: "the banner hides when there is no promotion",
					},
				},
			},
			{
				Key:  "data",
				Name: "Data",
				Nodes: []domaints.Node{
					{
						Key:    "schema",
						Status: "live",
						Does:   "the tables behind the shop",
						Entry:  domaints.File("src/schema.sql"),
						Fields: []string{"fish", "stock"},
						Expect: "orders keep the price at the time of sale",
					},
				},
			},
		},
	}.Document()
}

func main() {
	out := flag.String("out", "", "write canonical JSON to this path instead of stdout")
	flag.Parse()
	doc, err := build()
	if err != nil {
		fmt.Fprintf(os.Stderr, "build map: %v\n", err)
		os.Exit(1)
	}
	data, err := doc.CanonicalJSON()
	if err != nil {
		fmt.Fprintf(os.Stderr, "encode canonical map: %v\n", err)
		os.Exit(1)
	}
	if *out != "" {
		if err := os.WriteFile(*out, data, 0o644); err != nil {
			fmt.Fprintf(os.Stderr, "write %s: %v\n", *out, err)
			os.Exit(1)
		}
		return
	}
	if _, err := os.Stdout.Write(data); err != nil {
		fmt.Fprintf(os.Stderr, "write stdout: %v\n", err)
		os.Exit(1)
	}
}
