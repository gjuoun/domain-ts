// Package domaints implements the canonical feature-map JSON model, the native
// Go builder, the Tier1 gates (flatten/check/drift), and the render/list views.
//
// Canonical documents preserve declaration order: JSON objects are decoded into
// ordered Objects, never Go maps, and unknown repo fields are preserved verbatim.
package domaints

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"strconv"
	"strings"
)

// CanonicalVersion is the only supported canonical document version.
const CanonicalVersion = 1

// Value is a canonical JSON value: nil, string, bool, json.Number, an integer
// or float, []Value, []string, []any, or *Object.
type Value = any

// Member is one key/value pair inside an ordered JSON object.
type Member struct {
	Key   string
	Value Value
}

// Object is an insertion-ordered JSON object. Member order is part of the
// canonical contract: map, each area's nodes, and each node's children are
// walked in source order.
type Object struct {
	Members []Member
}

// NewObject returns an empty ordered object.
func NewObject() *Object { return &Object{} }

// Set adds or replaces a member. Replacing an existing key keeps its position.
func (o *Object) Set(key string, value Value) *Object {
	for i := range o.Members {
		if o.Members[i].Key == key {
			o.Members[i].Value = value
			return o
		}
	}
	o.Members = append(o.Members, Member{Key: key, Value: value})
	return o
}

// Get returns the value for key and whether the member is present.
func (o *Object) Get(key string) (Value, bool) {
	if o == nil {
		return nil, false
	}
	for _, m := range o.Members {
		if m.Key == key {
			return m.Value, true
		}
	}
	return nil, false
}

// Has reports whether key is present.
func (o *Object) Has(key string) bool {
	_, ok := o.Get(key)
	return ok
}

// Keys returns member keys in declaration order.
func (o *Object) Keys() []string {
	if o == nil {
		return nil
	}
	out := make([]string, len(o.Members))
	for i, m := range o.Members {
		out[i] = m.Key
	}
	return out
}

// MarshalJSON encodes the object in member order without HTML escaping.
func (o *Object) MarshalJSON() ([]byte, error) {
	var buf bytes.Buffer
	if err := writeJSON(&buf, o, false, 0); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// UnmarshalJSON decodes a JSON object into an ordered Object.
func (o *Object) UnmarshalJSON(data []byte) error {
	v, err := decodeValue(data)
	if err != nil {
		return err
	}
	obj, ok := v.(*Object)
	if !ok {
		return errors.New("expected a JSON object")
	}
	o.Members = obj.Members
	return nil
}

// Document is a validated canonical map document that preserves its source
// member order and unknown fields.
type Document struct {
	root *Object
}

// Parse decodes and validates a canonical JSON document.
func Parse(data []byte) (*Document, error) {
	v, err := decodeValue(data)
	if err != nil {
		return nil, err
	}
	root, ok := v.(*Object)
	if !ok {
		return nil, errors.New("canonical map: document must be an object")
	}
	return newDocument(root)
}

// NewDocument validates a programmatically constructed root object. The object
// is retained by reference; use Clone before mutating it afterwards.
func NewDocument(root *Object) (*Document, error) {
	return newDocument(root)
}

func newDocument(root *Object) (*Document, error) {
	if root == nil {
		return nil, errors.New("canonical map: document must be an object")
	}
	version, ok := root.Get("version")
	if !ok || !isNumberOne(version) {
		return nil, fmt.Errorf("canonical map: unsupported version %s", valueText(version, ok))
	}
	mapValue, hasMap := root.Get("map")
	mapObj, mapIsObj := mapValue.(*Object)
	if !hasMap || !mapIsObj {
		return nil, errors.New("canonical map: map must be an object")
	}
	for _, areaMember := range mapObj.Members {
		area, ok := areaMember.Value.(*Object)
		if !ok {
			return nil, fmt.Errorf("canonical map: area %s must be an object", areaMember.Key)
		}
		nodes, ok := area.Get("nodes")
		if !ok {
			return nil, fmt.Errorf("canonical map: map.%s.nodes must be an object", areaMember.Key)
		}
		if err := validateNodes(nodes, "map."+areaMember.Key+".nodes"); err != nil {
			return nil, err
		}
	}
	if labelsValue, ok := root.Get("labels"); ok {
		if _, isObj := labelsValue.(*Object); !isObj {
			return nil, errors.New("canonical map: labels must be an object")
		}
	}
	if statusesValue, ok := root.Get("statuses"); ok {
		arr, isArr := valueArray(statusesValue)
		if !isArr {
			return nil, errors.New("canonical map: statuses must be an array of strings")
		}
		for _, item := range arr {
			if _, isStr := item.(string); !isStr {
				return nil, errors.New("canonical map: statuses must be an array of strings")
			}
		}
	}
	return &Document{root: root}, nil
}

func validateNodes(raw Value, where string) error {
	obj, ok := raw.(*Object)
	if !ok {
		return fmt.Errorf("canonical map: %s must be an object", where)
	}
	for _, nodeMember := range obj.Members {
		node, ok := nodeMember.Value.(*Object)
		if !ok {
			return fmt.Errorf("canonical map: %s.%s must be an object", where, nodeMember.Key)
		}
		for _, field := range node.Members {
			if field.Key == "children" {
				if err := validateNodes(field.Value, where+"."+nodeMember.Key+".children"); err != nil {
					return err
				}
			}
		}
	}
	return nil
}

// Root returns the underlying ordered root object.
func (d *Document) Root() *Object { return d.root }

func (d *Document) mapObject() *Object {
	v, _ := d.root.Get("map")
	obj, _ := v.(*Object)
	return obj
}

// Areas returns area keys in declaration order.
func (d *Document) Areas() []string { return d.mapObject().Keys() }

// AreaName returns the display name of an area, falling back to its key.
func (d *Document) AreaName(key string) string {
	areaValue, ok := d.mapObject().Get(key)
	if !ok {
		return key
	}
	area, ok := areaValue.(*Object)
	if !ok {
		return key
	}
	nameValue, ok := area.Get("name")
	if !ok {
		return key
	}
	if name, isStr := nameValue.(string); isStr {
		return name
	}
	return key
}

// Label returns the display label for a status when labels are present.
func (d *Document) Label(status string) (string, bool) {
	labelsValue, ok := d.root.Get("labels")
	if !ok {
		return "", false
	}
	labels, ok := labelsValue.(*Object)
	if !ok {
		return "", false
	}
	value, ok := labels.Get(status)
	if !ok {
		return "", false
	}
	label, ok := value.(string)
	return label, ok
}

// ExplicitStatuses returns the status vocabulary declared on the document.
func (d *Document) ExplicitStatuses() ([]string, bool) {
	value, ok := d.root.Get("statuses")
	if !ok {
		return nil, false
	}
	arr, ok := valueArray(value)
	if !ok {
		return nil, false
	}
	out := make([]string, 0, len(arr))
	for _, item := range arr {
		if s, isStr := item.(string); isStr {
			out = append(out, s)
		}
	}
	return out, true
}

// Statuses returns the status vocabulary: the explicit statuses array when
// present, otherwise the de-duplicated string status values in flatten order.
func (d *Document) Statuses() []string {
	if explicit, ok := d.ExplicitStatuses(); ok {
		return explicit
	}
	seen := make(map[string]bool)
	out := make([]string, 0)
	for _, row := range d.Flatten() {
		value, ok := row.Node.Get("status")
		if !ok {
			continue
		}
		status, isStr := value.(string)
		if !isStr || seen[status] {
			continue
		}
		seen[status] = true
		out = append(out, status)
	}
	return out
}

// CanonicalJSON renders the document as deterministic canonical JSON: member
// order preserved, two-space indentation, no HTML escaping, trailing newline.
func (d *Document) CanonicalJSON() ([]byte, error) {
	if d == nil || d.root == nil {
		return nil, errors.New("canonical map: empty document")
	}
	var buf bytes.Buffer
	if err := writeJSON(&buf, d.root, true, 0); err != nil {
		return nil, err
	}
	buf.WriteByte('\n')
	return buf.Bytes(), nil
}

func decodeValue(data []byte) (Value, error) {
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.UseNumber()
	value, err := decodeTokenValue(dec)
	if err != nil {
		return nil, err
	}
	if tok, err := dec.Token(); err != io.EOF {
		if err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("unexpected trailing JSON token %v", tok)
	}
	return value, nil
}

func decodeTokenValue(dec *json.Decoder) (Value, error) {
	tok, err := dec.Token()
	if err != nil {
		return nil, err
	}
	delim, isDelim := tok.(json.Delim)
	if !isDelim {
		return tok, nil
	}
	switch delim {
	case '{':
		obj := NewObject()
		for dec.More() {
			keyTok, err := dec.Token()
			if err != nil {
				return nil, err
			}
			key, ok := keyTok.(string)
			if !ok {
				return nil, errors.New("json object key must be a string")
			}
			value, err := decodeTokenValue(dec)
			if err != nil {
				return nil, err
			}
			obj.Members = append(obj.Members, Member{Key: key, Value: value})
		}
		end, err := dec.Token()
		if err != nil {
			return nil, err
		}
		if d, ok := end.(json.Delim); !ok || d != '}' {
			return nil, errors.New("json object not terminated")
		}
		return obj, nil
	case '[':
		arr := make([]Value, 0)
		for dec.More() {
			item, err := decodeTokenValue(dec)
			if err != nil {
				return nil, err
			}
			arr = append(arr, item)
		}
		end, err := dec.Token()
		if err != nil {
			return nil, err
		}
		if d, ok := end.(json.Delim); !ok || d != ']' {
			return nil, errors.New("json array not terminated")
		}
		return arr, nil
	default:
		return nil, fmt.Errorf("unexpected JSON delimiter %q", delim)
	}
}

func writeJSON(w io.Writer, v Value, pretty bool, depth int) error {
	switch t := v.(type) {
	case nil:
		_, err := io.WriteString(w, "null")
		return err
	case *Object:
		if t == nil {
			_, err := io.WriteString(w, "null")
			return err
		}
		return writeObject(w, t, pretty, depth)
	case Object:
		return writeObject(w, &t, pretty, depth)
	case []Value:
		return writeArray(w, t, pretty, depth)
	case []string:
		arr := make([]Value, len(t))
		for i, item := range t {
			arr[i] = item
		}
		return writeArray(w, arr, pretty, depth)
	case string:
		quoted, err := quoteJSONString(t)
		if err != nil {
			return err
		}
		_, err = io.WriteString(w, quoted)
		return err
	case bool:
		_, err := io.WriteString(w, strconv.FormatBool(t))
		return err
	case json.Number:
		literal, err := normalizeNumberLiteral(t.String())
		if err != nil {
			return err
		}
		_, err = io.WriteString(w, literal)
		return err
	case int:
		return writeString(w, strconv.Itoa(t))
	case int8:
		return writeString(w, strconv.FormatInt(int64(t), 10))
	case int16:
		return writeString(w, strconv.FormatInt(int64(t), 10))
	case int32:
		return writeString(w, strconv.FormatInt(int64(t), 10))
	case int64:
		return writeString(w, strconv.FormatInt(t, 10))
	case uint:
		return writeString(w, strconv.FormatUint(uint64(t), 10))
	case uint8:
		return writeString(w, strconv.FormatUint(uint64(t), 10))
	case uint16:
		return writeString(w, strconv.FormatUint(uint64(t), 10))
	case uint32:
		return writeString(w, strconv.FormatUint(uint64(t), 10))
	case uint64:
		return writeString(w, strconv.FormatUint(t, 10))
	case float32:
		return writeString(w, formatJSONFloat(float64(t)))
	case float64:
		if math.IsNaN(t) || math.IsInf(t, 0) {
			return errors.New("json: unsupported non-finite number")
		}
		return writeString(w, formatJSONFloat(t))
	default:
		// Fallback for repo-vocabulary values built from maps or structs:
		// encoding/json sorts map keys, so the output stays deterministic.
		data, err := json.Marshal(t)
		if err != nil {
			return err
		}
		parsed, err := decodeValue(data)
		if err != nil {
			return err
		}
		return writeJSON(w, parsed, pretty, depth)
	}
}

func writeString(w io.Writer, s string) error {
	_, err := io.WriteString(w, s)
	return err
}

func writeObject(w io.Writer, o *Object, pretty bool, depth int) error {
	if len(o.Members) == 0 {
		_, err := io.WriteString(w, "{}")
		return err
	}
	if _, err := io.WriteString(w, "{"); err != nil {
		return err
	}
	for i, m := range o.Members {
		if i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return err
			}
		}
		if pretty {
			if _, err := io.WriteString(w, "\n"+strings.Repeat("  ", depth+1)); err != nil {
				return err
			}
		}
		key, err := quoteJSONString(m.Key)
		if err != nil {
			return err
		}
		if _, err := io.WriteString(w, key); err != nil {
			return err
		}
		sep := ":"
		if pretty {
			sep = ": "
		}
		if _, err := io.WriteString(w, sep); err != nil {
			return err
		}
		if err := writeJSON(w, m.Value, pretty, depth+1); err != nil {
			return err
		}
	}
	if pretty {
		if _, err := io.WriteString(w, "\n"+strings.Repeat("  ", depth)); err != nil {
			return err
		}
	}
	_, err := io.WriteString(w, "}")
	return err
}

func writeArray(w io.Writer, arr []Value, pretty bool, depth int) error {
	if len(arr) == 0 {
		_, err := io.WriteString(w, "[]")
		return err
	}
	if _, err := io.WriteString(w, "["); err != nil {
		return err
	}
	for i, item := range arr {
		if i > 0 {
			if _, err := io.WriteString(w, ","); err != nil {
				return err
			}
		}
		if pretty {
			if _, err := io.WriteString(w, "\n"+strings.Repeat("  ", depth+1)); err != nil {
				return err
			}
		}
		if err := writeJSON(w, item, pretty, depth+1); err != nil {
			return err
		}
	}
	if pretty {
		if _, err := io.WriteString(w, "\n"+strings.Repeat("  ", depth)); err != nil {
			return err
		}
	}
	_, err := io.WriteString(w, "]")
	return err
}

func quoteJSONString(s string) (string, error) {
	var buf bytes.Buffer
	enc := json.NewEncoder(&buf)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(s); err != nil {
		return "", err
	}
	return strings.TrimSuffix(buf.String(), "\n"), nil
}

func normalizeNumberLiteral(s string) (string, error) {
	if s == "" {
		return "", errors.New("json: empty number literal")
	}
	dec := json.NewDecoder(strings.NewReader(s))
	dec.UseNumber()
	tok, err := dec.Token()
	if err != nil {
		return "", fmt.Errorf("json: invalid number %q", s)
	}
	number, ok := tok.(json.Number)
	if !ok {
		return "", fmt.Errorf("json: invalid number %q", s)
	}
	if _, err := dec.Token(); err != io.EOF {
		return "", fmt.Errorf("json: invalid number %q", s)
	}
	return number.String(), nil
}

func formatJSONFloat(f float64) string {
	if f == 0 {
		return "0"
	}
	abs := math.Abs(f)
	if abs >= 1e-6 && abs < 1e21 {
		return strconv.FormatFloat(f, 'f', -1, 64)
	}
	s := strconv.FormatFloat(f, 'e', -1, 64)
	return trimExponentZeros(s)
}

func trimExponentZeros(s string) string {
	idx := strings.IndexAny(s, "eE")
	if idx < 0 {
		return s
	}
	mantissa, exp := s[:idx], s[idx+1:]
	sign := ""
	if len(exp) > 0 && (exp[0] == '+' || exp[0] == '-') {
		sign, exp = exp[:1], exp[1:]
	}
	exp = strings.TrimLeft(exp, "0")
	if exp == "" {
		exp = "0"
	}
	return mantissa + "e" + sign + exp
}

func valueArray(v Value) ([]Value, bool) {
	switch t := v.(type) {
	case []Value:
		return t, true
	case []string:
		out := make([]Value, len(t))
		for i, item := range t {
			out[i] = item
		}
		return out, true
	default:
		return nil, false
	}
}

func numberFloat(v Value) (float64, bool) {
	switch n := v.(type) {
	case json.Number:
		f, err := strconv.ParseFloat(n.String(), 64)
		return f, err == nil
	case int:
		return float64(n), true
	case int8:
		return float64(n), true
	case int16:
		return float64(n), true
	case int32:
		return float64(n), true
	case int64:
		return float64(n), true
	case uint:
		return float64(n), true
	case uint8:
		return float64(n), true
	case uint16:
		return float64(n), true
	case uint32:
		return float64(n), true
	case uint64:
		return float64(n), true
	case float32:
		return float64(n), true
	case float64:
		return n, true
	default:
		return 0, false
	}
}

func isNumberOne(v Value) bool {
	f, ok := numberFloat(v)
	return ok && f == 1
}

func valueText(v Value, present bool) string {
	if !present {
		return "undefined"
	}
	return jsString(v)
}

// jsString mirrors JavaScript template-string interpolation for the values the
// Tier1 problem strings can contain.
func jsString(v Value) string {
	switch t := v.(type) {
	case nil:
		return "null"
	case string:
		return t
	case bool:
		return strconv.FormatBool(t)
	case json.Number:
		if f, err := strconv.ParseFloat(t.String(), 64); err == nil {
			return formatJSONFloat(f)
		}
		return t.String()
	case *Object:
		if t == nil {
			return "null"
		}
		return "[object Object]"
	case []Value, []string:
		arr, _ := valueArray(t)
		parts := make([]string, len(arr))
		for i, item := range arr {
			if item == nil {
				parts[i] = ""
			} else {
				parts[i] = jsString(item)
			}
		}
		return strings.Join(parts, ",")
	default:
		if f, ok := numberFloat(v); ok {
			return formatJSONFloat(f)
		}
		return fmt.Sprintf("%v", v)
	}
}

func isEmptyValue(v Value) bool {
	if v == nil {
		return true
	}
	if s, ok := v.(string); ok {
		return s == ""
	}
	if arr, ok := valueArray(v); ok {
		return len(arr) == 0
	}
	return false
}

func isTruthy(v Value) bool {
	switch t := v.(type) {
	case nil:
		return false
	case bool:
		return t
	case string:
		return t != ""
	case json.Number:
		f, err := strconv.ParseFloat(t.String(), 64)
		if err != nil {
			return true
		}
		return f != 0 && !math.IsNaN(f)
	default:
		if f, ok := numberFloat(v); ok {
			return f != 0 && !math.IsNaN(f)
		}
		// Arrays and objects are truthy in JavaScript, even when empty.
		return true
	}
}
