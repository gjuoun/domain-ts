package domaints

import "encoding/json"

// Builder assembles a canonical document natively in Go while preserving
// declaration order: areas, nodes, children, fields, labels, and statuses are
// all recorded in call order, never iterated from a Go map.
type Builder struct {
	mapObj      *Object
	labels      []Member
	hasLabels   bool
	statuses    []string
	hasStatuses bool
}

// NewBuilder returns an empty canonical map builder.
func NewBuilder() *Builder {
	return &Builder{mapObj: NewObject()}
}

// Label registers a status display label (kept in call order).
func (b *Builder) Label(status, label string) *Builder {
	b.hasLabels = true
	for i := range b.labels {
		if b.labels[i].Key == status {
			b.labels[i].Value = label
			return b
		}
	}
	b.labels = append(b.labels, Member{Key: status, Value: label})
	return b
}

// Statuses sets the explicit status vocabulary.
func (b *Builder) Statuses(statuses ...string) *Builder {
	b.hasStatuses = true
	b.statuses = append([]string(nil), statuses...)
	return b
}

// Area starts (or reopens) an area in map member order.
func (b *Builder) Area(key, name string) *AreaBuilder {
	if existing, ok := b.mapObj.Get(key); ok {
		if area, ok := existing.(*Object); ok {
			area.Set("name", name)
			if nodesValue, ok := area.Get("nodes"); ok {
				if nodes, ok := nodesValue.(*Object); ok {
					return &AreaBuilder{builder: b, area: area, nodes: nodes, key: key}
				}
			}
			nodes := NewObject()
			area.Set("nodes", nodes)
			return &AreaBuilder{builder: b, area: area, nodes: nodes, key: key}
		}
	}
	area := NewObject()
	area.Set("name", name)
	nodes := NewObject()
	area.Set("nodes", nodes)
	b.mapObj.Set(key, area)
	return &AreaBuilder{builder: b, area: area, nodes: nodes, key: key}
}

// AreaBuilder places nodes into one area in declaration order.
type AreaBuilder struct {
	builder *Builder
	area    *Object
	nodes   *Object
	key     string
}

// Node adds a top-level node to the area.
func (a *AreaBuilder) Node(segment string, node *NodeBuilder) *AreaBuilder {
	if node == nil {
		node = NewNode()
	}
	a.nodes.Set(segment, node.obj)
	return a
}

// NodeBuilder assembles one node in field declaration order.
type NodeBuilder struct {
	obj *Object
}

// NewNode returns an empty node builder.
func NewNode() *NodeBuilder { return &NodeBuilder{obj: NewObject()} }

// Field records an arbitrary repo-vocabulary field.
func (n *NodeBuilder) Field(name string, value Value) *NodeBuilder {
	n.obj.Set(name, value)
	return n
}

// Status sets the required node status.
func (n *NodeBuilder) Status(status string) *NodeBuilder { return n.Field("status", status) }

// Does sets the prose description field.
func (n *NodeBuilder) Does(does string) *NodeBuilder { return n.Field("does", does) }

// Expect sets the observable expectation.
func (n *NodeBuilder) Expect(expect string) *NodeBuilder { return n.Field("expect", expect) }

// Entry sets a string entry pointer.
func (n *NodeBuilder) Entry(file string) *NodeBuilder { return n.Field("entry", file) }

// EntrySymbol sets an object entry pointer { file, symbol? }.
func (n *NodeBuilder) EntrySymbol(file, symbol string) *NodeBuilder {
	pointer := NewObject()
	pointer.Set("file", file)
	if symbol != "" {
		pointer.Set("symbol", symbol)
	}
	return n.Field("entry", pointer)
}

// DependsOn sets the checkable dependency edges.
func (n *NodeBuilder) DependsOn(keys ...string) *NodeBuilder {
	arr := make([]Value, len(keys))
	for i, key := range keys {
		arr[i] = key
	}
	return n.Field("dependsOn", arr)
}

// Child adds a child node, preserving child declaration order.
func (n *NodeBuilder) Child(segment string, child *NodeBuilder) *NodeBuilder {
	if child == nil {
		child = NewNode()
	}
	var children *Object
	if value, ok := n.obj.Get("children"); ok {
		if existing, ok := value.(*Object); ok {
			children = existing
		}
	}
	if children == nil {
		children = NewObject()
		n.obj.Set("children", children)
	}
	children.Set(segment, child.obj)
	return n
}

// Document builds an independent, validated canonical document. When no
// explicit statuses were set, the vocabulary is the de-duplicated status
// values in flatten order, matching the reference exporter.
func (b *Builder) Document() (*Document, error) {
	root := NewObject()
	root.Set("version", json.Number("1"))
	root.Set("map", cloneValue(b.mapObj))
	if b.hasStatuses {
		root.Set("statuses", stringValues(b.statuses))
	} else {
		provisional := &Document{root: root}
		root.Set("statuses", stringValues(provisional.Statuses()))
	}
	if b.hasLabels {
		labels := NewObject()
		for _, member := range b.labels {
			labels.Members = append(labels.Members, Member{Key: member.Key, Value: member.Value})
		}
		root.Set("labels", labels)
	}
	return newDocument(root)
}

// CanonicalJSON builds the document and encodes it as canonical JSON.
func (b *Builder) CanonicalJSON() ([]byte, error) {
	doc, err := b.Document()
	if err != nil {
		return nil, err
	}
	return doc.CanonicalJSON()
}

func cloneValue(v Value) Value {
	switch t := v.(type) {
	case *Object:
		if t == nil {
			return nil
		}
		out := NewObject()
		out.Members = make([]Member, len(t.Members))
		for i, member := range t.Members {
			out.Members[i] = Member{Key: member.Key, Value: cloneValue(member.Value)}
		}
		return out
	case []Value:
		out := make([]Value, len(t))
		for i, item := range t {
			out[i] = cloneValue(item)
		}
		return out
	case []string:
		out := make([]string, len(t))
		copy(out, t)
		return out
	default:
		return t
	}
}

func stringValues(items []string) []Value {
	out := make([]Value, len(items))
	for i, item := range items {
		out[i] = item
	}
	return out
}
