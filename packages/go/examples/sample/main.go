// Command sample is the native Go builder example: it builds a map tree in Go
// and emits the canonical JSON document on stdout (or to -out).
package main

import (
	"flag"
	"fmt"
	"os"

	domaints "github.com/gjuoun/domain-ts/packages/go"
)

func build() (*domaints.Document, error) {
	b := domaints.NewBuilder()
	b.Statuses("live", "wip", "stub")
	b.Label("live", "可用").Label("wip", "进行中").Label("stub", "占位")

	b.Area("storefront", "Storefront").
		Node("home", domaints.NewNode().
			Status("live").
			Does("landing page").
			Entry("src/home.ts").
			Expect("the landing page renders")).
		Node("catalog", domaints.NewNode().
			Status("live").
			Does("browse every fish").
			EntrySymbol("src/catalog.ts", "Catalog").
			DependsOn("storefront-home").
			Expect("an empty filter result shows the empty state").
			Child("filter", domaints.NewNode().
				Status("live").
				Does("narrows the catalog").
				Entry("src/filter.ts").
				DependsOn("storefront-catalog").
				Expect("choosing salmon keeps only salmon")).
			Child("sort", domaints.NewNode().
				Status("wip").
				Does("orders the grid").
				Entry("src/sort.ts").
				DependsOn("storefront-catalog-filter").
				Expect("switching sort reorders the grid"))).
		Node("promo", domaints.NewNode().
			Status("stub").
			Does("seasonal banner").
			Entry("src/promo.ts").
			Expect("the banner hides when there is no promotion"))

	b.Area("data", "Data").
		Node("schema", domaints.NewNode().
			Status("live").
			Does("the tables behind the shop").
			Entry("src/schema.sql").
			Field("fields", []string{"fish", "stock"}).
			Expect("orders keep the price at the time of sale"))

	return b.Document()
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
