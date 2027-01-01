package domaints

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

// CheckWithStatuses runs the Tier1 structure gate. A nil statuses slice uses
// the document's resolved status vocabulary; a non-nil slice overrides it.
// Problem strings are byte-identical to the reference TypeScript
// implementation in packages/ts/src/gates.ts.
func (d *Document) CheckWithStatuses(statuses []string) []string {
	rows := d.Flatten()
	vocab := statuses
	if vocab == nil {
		vocab = d.Statuses()
	}
	known := make(map[string]bool, len(vocab))
	for _, s := range vocab {
		known[s] = true
	}

	problems := make([]string, 0)
	keys := make(map[string]bool, len(rows))
	for _, row := range rows {
		if keys[row.Key] {
			problems = append(problems, fmt.Sprintf("duplicate key: %s", row.Key))
		}
		keys[row.Key] = true

		statusValue, hasStatus := row.Node.Get("status")
		status, isStr := statusValue.(string)
		if !hasStatus || !isStr || !known[status] {
			problems = append(problems, fmt.Sprintf("illegal status: %s = %s", row.Key, statusText(row.Node)))
		}

		entryValue, hasEntry := row.Node.Get("entry")
		if !hasEntry || isEmptyValue(entryValue) {
			problems = append(problems, fmt.Sprintf("missing entry: %s", row.Key))
		}

		expectValue, hasExpect := row.Node.Get("expect")
		if !hasExpect || !isTruthy(expectValue) {
			problems = append(problems, fmt.Sprintf("missing expect: %s", row.Key))
		}
	}
	if len(rows) == 0 {
		problems = append(problems, "empty map: no nodes")
	}
	for _, row := range rows {
		dependsValue, ok := row.Node.Get("dependsOn")
		if !ok || dependsValue == nil {
			continue
		}
		if arr, isArr := valueArray(dependsValue); isArr {
			for _, dep := range arr {
				depKey := jsString(dep)
				if !keys[depKey] {
					problems = append(problems, fmt.Sprintf("dangling dependsOn: %s -> %s", row.Key, depKey))
				}
			}
			continue
		}
		if text, isStr := dependsValue.(string); isStr {
			// A bare string iterates per character, mirroring JS for...of,
			// Python str iteration, Rust chars() and Grace's UTF-8 slicing.
			for _, ch := range text {
				depKey := string(ch)
				if !keys[depKey] {
					problems = append(problems, fmt.Sprintf("dangling dependsOn: %s -> %s", row.Key, depKey))
				}
			}
			continue
		}
		problems = append(problems, fmt.Sprintf("dangling dependsOn: %s -> %s", row.Key, jsString(dependsValue)))
	}
	return problems
}

// Check runs the Tier1 structure gate with the document's own status vocabulary.
func (d *Document) Check() []string { return d.CheckWithStatuses(nil) }

// Drift runs the Tier1 pointer gate: every entry file must exist under repo.
func (d *Document) Drift(repo string) []string {
	root := expandTilde(repo)
	problems := make([]string, 0)
	for _, row := range d.Flatten() {
		entryValue, ok := row.Node.Get("entry")
		if !ok {
			continue
		}
		file := entryFile(entryValue)
		if file == "" {
			continue
		}
		if _, err := os.Stat(filepath.Join(root, file)); err != nil {
			problems = append(problems, fmt.Sprintf("missing entry file: %s -> %s", row.Key, file))
		}
	}
	return problems
}

func entryFile(value Value) string {
	switch entry := value.(type) {
	case string:
		return entry
	case *Object:
		if entry == nil {
			return ""
		}
		fileValue, ok := entry.Get("file")
		if !ok {
			return ""
		}
		file, isStr := fileValue.(string)
		if !isStr {
			return ""
		}
		return file
	default:
		return ""
	}
}

func expandTilde(repo string) string {
	if repo == "~" {
		if home, err := os.UserHomeDir(); err == nil {
			return home
		}
		return repo
	}
	if strings.HasPrefix(repo, "~/") {
		if home, err := os.UserHomeDir(); err == nil {
			return filepath.Join(home, repo[2:])
		}
	}
	return repo
}

func statusText(node *Object) string {
	if node == nil {
		return "undefined"
	}
	value, ok := node.Get("status")
	if !ok {
		return "undefined"
	}
	return jsString(value)
}
