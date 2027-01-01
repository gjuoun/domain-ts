package domaints

import (
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

// Version is the CLI package version printed by --version.
const Version = "0.4.1"

const usage = `domain-ts (Go) — feature map over canonical JSON

usage: domain-ts <command> [--map map.json] [--repo .]

commands:
  check               structure gate: status, entry, expect, dangling dependsOn
  drift               pointer gate: every entry file exists
  render              print the generated markdown view (every field)
  list                every key: key [status] — does (--status <s> filters)

options:
  --map <path>        canonical JSON map document (default docs/features/map.json)
  --repo <path>       repo root for drift (default .)
  --statuses <a,b>    status vocabulary override for check
  --status <s>        filter list output by status
  --version, -v       print the package version
  --help, -h          print this help
`

// RunCLI executes one CLI invocation and returns the process exit code.
func RunCLI(args []string, stdout, stderr io.Writer) int {
	valueFlags := map[string]bool{"--map": true, "--repo": true, "--statuses": true, "--status": true}
	flags := make(map[string]string)
	flagsSet := make(map[string]bool)
	positional := make([]string, 0)
	for i := 0; i < len(args); i++ {
		arg := args[i]
		if arg == "--help" || arg == "-h" || arg == "help" {
			fmt.Fprint(stdout, usage)
			return 0
		}
		if arg == "--version" || arg == "-v" {
			fmt.Fprintln(stdout, Version)
			return 0
		}
		if strings.HasPrefix(arg, "--") {
			name, value, hasValue := strings.Cut(arg, "=")
			if valueFlags[name] {
				if !hasValue {
					if i+1 < len(args) {
						i++
						value = args[i]
					}
				}
				flags[name] = value
				flagsSet[name] = true
			}
			continue
		}
		positional = append(positional, arg)
	}
	sub := "render"
	if len(positional) > 0 {
		sub = positional[0]
	}
	if sub != "check" && sub != "drift" && sub != "render" && sub != "list" {
		fmt.Fprintf(stderr, "unknown subcommand: %s (check | drift | render | list)\n", sub)
		return 1
	}

	mapPath := "docs/features/map.json"
	if v, ok := flags["--map"]; ok {
		mapPath = v
	}
	if abs, err := filepath.Abs(mapPath); err == nil {
		mapPath = abs
	}
	repoPath := "."
	if v, ok := flags["--repo"]; ok {
		repoPath = v
	}

	data, err := os.ReadFile(mapPath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			fmt.Fprintf(stderr, "map not found: %s\n", mapPath)
			fmt.Fprintf(stderr, "pass --map <path> to a canonical JSON map\n")
			return 1
		}
		fmt.Fprintf(stderr, "map not found: %s: %s\n", mapPath, err)
		return 1
	}
	doc, err := Parse(data)
	if err != nil {
		fmt.Fprintf(stderr, "invalid canonical map: %s: %s\n", mapPath, err)
		return 1
	}

	switch sub {
	case "check":
		var override []string
		if flagsSet["--statuses"] && flags["--statuses"] != "" {
			for _, part := range strings.Split(flags["--statuses"], ",") {
				override = append(override, strings.TrimSpace(part))
			}
		}
		problems := doc.CheckWithStatuses(override)
		if len(problems) > 0 {
			for _, problem := range problems {
				fmt.Fprintf(stderr, "problem: %s\n", problem)
			}
			return 1
		}
		fmt.Fprintf(stdout, "ok: %d nodes, %d areas\n", len(doc.Flatten()), len(doc.Areas()))
		return 0
	case "drift":
		problems := doc.Drift(repoPath)
		if len(problems) > 0 {
			for _, problem := range problems {
				fmt.Fprintf(stderr, "drift: %s\n", problem)
			}
			return 1
		}
		fmt.Fprintf(stdout, "ok: every pointer still resolves in %s\n", repoPath)
		return 0
	case "render":
		fmt.Fprintln(stdout, doc.Render())
		return 0
	case "list":
		lines := doc.List(flags["--status"])
		fmt.Fprintln(stdout, strings.Join(lines, "\n"))
		return 0
	}
	return 1
}
