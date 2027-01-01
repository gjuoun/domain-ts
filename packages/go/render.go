package domaints

import (
	"fmt"
	"strings"
	"unicode"
)

// Render prints the generated markdown view: every field, in declaration
// order, matching the reference TypeScript render output.
func (d *Document) Render() string {
	lines := []string{"# feature map (generated — do not edit)", ""}
	currentArea := ""
	for _, row := range d.Flatten() {
		if row.Area != currentArea {
			currentArea = row.Area
			name := d.AreaName(row.Area)
			if lines[len(lines)-1] != "" {
				lines = append(lines, "")
			}
			if name != "" && name != row.Area {
				lines = append(lines, fmt.Sprintf("## %s — %s", row.Area, name))
			} else {
				lines = append(lines, fmt.Sprintf("## %s", row.Area))
			}
			lines = append(lines, "")
		}
		indent := strings.Repeat("  ", maxInt(0, row.Depth-1))
		lines = append(lines, d.nodeLines(row, indent)...)
	}
	return strings.Join(lines, "\n")
}

func (d *Document) nodeLines(row Flat, indent string) []string {
	status := renderStatus(row.Node)
	label := status
	if translated, ok := d.Label(status); ok {
		label = translated
	}
	lines := []string{fmt.Sprintf("%s- `%s` [%s]", indent, row.Key, label)}
	for _, member := range row.Node.Members {
		if member.Key == "status" || member.Key == "children" {
			continue
		}
		if member.Key == "entry" {
			if entry := pointerText(member.Value); entry != "" {
				lines = append(lines, fmt.Sprintf("%s  - entry: %s", indent, entry))
			}
			continue
		}
		lines = append(lines, fieldLines(member.Key, member.Value, indent)...)
	}
	return lines
}

func fieldLines(name string, value Value, indent string) []string {
	pad := indent + "  "
	if isArrayWithObject(value) {
		arr, _ := valueArray(value)
		lines := []string{fmt.Sprintf("%s- %s:", pad, name)}
		for _, item := range arr {
			lines = append(lines, fmt.Sprintf("%s  - %s", pad, inlineValue(item)))
		}
		return lines
	}
	parts := strings.Split(inlineValue(value), "\n")
	lines := []string{fmt.Sprintf("%s- %s: %s", pad, name, parts[0])}
	for _, line := range parts[1:] {
		lines = append(lines, pad+"  "+line)
	}
	return lines
}

func isArrayWithObject(value Value) bool {
	arr, ok := valueArray(value)
	if !ok {
		return false
	}
	for _, item := range arr {
		if isObjectLike(item) {
			return true
		}
	}
	return false
}

func isObjectLike(value Value) bool {
	if value == nil {
		return false
	}
	switch value.(type) {
	case *Object, []Value, []string:
		return true
	default:
		return false
	}
}

func inlineValue(value Value) string {
	switch v := value.(type) {
	case nil:
		return "null"
	case string:
		return v
	case bool:
		return fmt.Sprintf("%t", v)
	case *Object:
		if v == nil {
			return "null"
		}
		parts := make([]string, 0, len(v.Members))
		for _, member := range v.Members {
			parts = append(parts, fmt.Sprintf("%s: %s", member.Key, inlineValue(member.Value)))
		}
		return strings.Join(parts, " · ")
	default:
		if arr, ok := valueArray(v); ok {
			parts := make([]string, len(arr))
			for i, item := range arr {
				parts[i] = inlineValue(item)
			}
			return strings.Join(parts, " · ")
		}
		if f, ok := numberFloat(v); ok {
			return formatJSONFloat(f)
		}
		return fmt.Sprintf("%v", v)
	}
}

func pointerText(value Value) string {
	switch p := value.(type) {
	case string:
		return p
	case *Object:
		if p == nil {
			return ""
		}
		if fileValue, ok := p.Get("file"); ok {
			if symbol, hasSymbol := p.Get("symbol"); hasSymbol && isTruthy(symbol) {
				return jsString(fileValue) + "#" + jsString(symbol)
			}
			if file, isStr := fileValue.(string); isStr {
				return file
			}
			return ""
		}
		methodValue, hasMethod := p.Get("method")
		pathValue, hasPath := p.Get("path")
		if hasMethod && isTruthy(methodValue) {
			return jsString(methodValue) + " " + valueIfPresent(pathValue, hasPath)
		}
		if hasPath {
			if path, isStr := pathValue.(string); isStr {
				return path
			}
			return jsString(pathValue)
		}
		return ""
	default:
		return ""
	}
}

func valueIfPresent(value Value, present bool) string {
	if !present {
		return ""
	}
	return jsString(value)
}

func renderStatus(node *Object) string {
	if node == nil {
		return ""
	}
	value, ok := node.Get("status")
	if !ok || value == nil {
		return ""
	}
	return jsString(value)
}

// Summary renders the one-line list entry: key [status] — does.
func (d *Document) Summary(row Flat) string {
	status := renderStatus(row.Node)
	label := status
	if translated, ok := d.Label(status); ok {
		label = translated
	}
	text := ""
	if doesValue, ok := row.Node.Get("does"); ok {
		if does, isStr := doesValue.(string); isStr {
			text = does
		} else if expectValue, ok := row.Node.Get("expect"); ok {
			if expect, isStr := expectValue.(string); isStr {
				text = expect
			}
		}
	} else if expectValue, ok := row.Node.Get("expect"); ok {
		if expect, isStr := expectValue.(string); isStr {
			text = expect
		}
	}
	if text == "" {
		return fmt.Sprintf("%s [%s]", row.Key, label)
	}
	return fmt.Sprintf("%s [%s] — %s", row.Key, label, oneLine(text, 120))
}

func oneLine(s string, max int) string {
	flat := strings.Join(strings.FieldsFunc(s, unicode.IsSpace), " ")
	runes := []rune(flat)
	if max > 0 && len(runes) > max {
		return string(runes[:max-1]) + "…"
	}
	return flat
}

// List returns the list entries for rows; a non-empty status filters rows by
// exact status value.
func (d *Document) List(statusFilter string) []string {
	lines := make([]string, 0)
	for _, row := range d.Flatten() {
		if statusFilter != "" {
			value, ok := row.Node.Get("status")
			if !ok {
				continue
			}
			status, isStr := value.(string)
			if !isStr || status != statusFilter {
				continue
			}
		}
		lines = append(lines, d.Summary(row))
	}
	return lines
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}
