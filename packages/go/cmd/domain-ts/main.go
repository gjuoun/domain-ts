package main

import (
	"os"

	domaints "github.com/gjuoun/domain-ts/packages/go"
)

func main() {
	os.Exit(domaints.RunCLI(os.Args[1:], os.Stdout, os.Stderr))
}
