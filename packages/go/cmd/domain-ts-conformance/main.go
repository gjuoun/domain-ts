package main

import (
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"unicode/utf16"

	domaints "github.com/gjuoun/domain-ts/packages/go"
)

type ExpectedRow struct {
	Key    string `json:"key"`
	Area   string `json:"area"`
	Depth  int    `json:"depth"`
	Parent string `json:"parent"`
}

type Expected struct {
	Keys    []string      `json:"keys"`
	Flatten []ExpectedRow `json:"flatten"`
	Check   []string      `json:"check"`
	Drift   []string      `json:"drift"`
}

func main() {
	fixtures := flag.String("fixtures", "../../conformance/fixtures", "path to conformance fixtures")
	flag.Parse()
	os.Exit(run(*fixtures, os.Stdout, os.Stderr))
}

func run(fixturesDir string, stdout, stderr io.Writer) int {
	entries, err := os.ReadDir(fixturesDir)
	if err != nil {
		fmt.Fprintf(stderr, "read fixtures dir: %v\n", err)
		return 1
	}
	names := make([]string, 0)
	for _, entry := range entries {
		name := entry.Name()
		if entry.IsDir() {
			continue
		}
		if strings.HasSuffix(name, ".json") && !strings.HasSuffix(name, ".expected.json") {
			names = append(names, name)
		}
	}
	sort.Strings(names)
	if len(names) == 0 {
		fmt.Fprintf(stderr, "no conformance fixtures found in %s\n", fixturesDir)
		return 1
	}
	failed := 0
	for _, file := range names {
		name := strings.TrimSuffix(file, ".json")
		inputPath := filepath.Join(fixturesDir, file)
		expectedPath := filepath.Join(fixturesDir, name+".expected.json")
		line, failures := runFixture(name, inputPath, expectedPath, fixturesDir)
		if len(failures) > 0 {
			failed++
			fmt.Fprintf(stderr, "FAIL %s\n", name)
			for _, failure := range failures {
				fmt.Fprintf(stderr, "  %s\n", strings.ReplaceAll(failure, "\n", "\n  "))
			}
			continue
		}
		fmt.Fprintln(stdout, line)
	}
	if failed > 0 {
		fmt.Fprintf(stderr, "%d/%d fixture(s) failed\n", failed, len(names))
		return 1
	}
	fmt.Fprintf(stdout, "ok: %d Go Tier1 fixtures match expected (sorted problems, keys set)\n", len(names))
	return 0
}

func runFixture(name, inputPath, expectedPath, fixturesDir string) (string, []string) {
	inputData, err := os.ReadFile(inputPath)
	if err != nil {
		return "", []string{fmt.Sprintf("read input: %v", err)}
	}
	expectedData, err := os.ReadFile(expectedPath)
	if err != nil {
		return "", []string{fmt.Sprintf("read expected: %v", err)}
	}
	doc, err := domaints.Parse(inputData)
	if err != nil {
		return "", []string{fmt.Sprintf("parse: %v", err)}
	}
	var expected Expected
	if err := json.Unmarshal(expectedData, &expected); err != nil {
		return "", []string{fmt.Sprintf("parse expected: %v", err)}
	}

	flat := doc.Flatten()
	rows := make([]ExpectedRow, 0, len(flat))
	for _, row := range flat {
		rows = append(rows, ExpectedRow{
			Key:    row.Key,
			Area:   row.Area,
			Depth:  row.Depth,
			Parent: row.Parent,
		})
	}
	keySet := make(map[string]bool)
	keys := make([]string, 0)
	for _, row := range flat {
		if !keySet[row.Key] {
			keySet[row.Key] = true
			keys = append(keys, row.Key)
		}
	}
	sortStrings(keys)
	problems := sortedStrings(doc.Check())
	repo := filepath.Join(fixturesDir, "empty.repo")
	candidate := filepath.Join(fixturesDir, name+".repo")
	if _, err := os.Stat(candidate); err == nil {
		repo = candidate
	}
	driftProblems := sortedStrings(doc.Drift(repo))

	failures := make([]string, 0)
	if !sameJSON(rows, expected.Flatten) {
		failures = append(failures, diff("flatten", rows, expected.Flatten))
	}
	if !sameJSON(keys, expected.Keys) {
		failures = append(failures, diff("keys", keys, expected.Keys))
	}
	if !sameJSON(problems, expected.Check) {
		failures = append(failures, diff("check", problems, expected.Check))
	}
	if !sameJSON(driftProblems, expected.Drift) {
		failures = append(failures, diff("drift", driftProblems, expected.Drift))
	}
	if len(failures) > 0 {
		return "", failures
	}
	return fmt.Sprintf("ok %s (rows=%d, keys=%d, check=%d, drift=%d)", name, len(rows), len(keys), len(problems), len(driftProblems)), nil
}

func sameJSON(a, b any) bool {
	am, errA := json.Marshal(a)
	bm, errB := json.Marshal(b)
	if errA != nil || errB != nil {
		return false
	}
	return bytes.Equal(am, bm)
}

func diff(label string, actual, expected any) string {
	am, _ := json.Marshal(actual)
	em, _ := json.Marshal(expected)
	return fmt.Sprintf("%s\n  expected: %s\n  actual:   %s", label, em, am)
}

func sortedStrings(items []string) []string {
	out := make([]string, len(items))
	copy(out, items)
	sortStrings(out)
	return out
}

func sortStrings(items []string) {
	sort.Slice(items, func(i, j int) bool {
		return compareUTF16(items[i], items[j]) < 0
	})
}

// compareUTF16 matches JavaScript string ordering (UTF-16 code units), which
// the reference fixtures use to sort problem strings.
func compareUTF16(a, b string) int {
	ua := utf16.Encode([]rune(a))
	ub := utf16.Encode([]rune(b))
	n := len(ua)
	if len(ub) < n {
		n = len(ub)
	}
	for i := 0; i < n; i++ {
		if ua[i] != ub[i] {
			if ua[i] < ub[i] {
				return -1
			}
			return 1
		}
	}
	switch {
	case len(ua) < len(ub):
		return -1
	case len(ua) > len(ub):
		return 1
	default:
		return 0
	}
}
