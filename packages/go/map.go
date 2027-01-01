package domaints

// Map is the declarative Go authoring surface: a readable nested literal that
// mirrors the TypeScript fish-shop.ts map. Areas, nodes, and children are
// ordered slices, so canonical declaration order is preserved without builder
// chaining.
type Map struct {
	Statuses []string
	Labels   []Label
	Areas    []Area
}

// Label gives one status its display text.
type Label struct {
	Status string
	Text   string
}

// Area is one top-level area of the map and its ordered nodes.
type Area struct {
	Key   string
	Name  string
	Nodes []Node
}

// Node is one feature node. Field names are Go identifiers, not JSON string
// keys; empty values are omitted from the canonical document.
type Node struct {
	Key       string
	Status    string
	Does      string
	Entry     Entry
	Fields    []string
	DependsOn []string
	Expect    string
	Children  []Node
	Extra     []Field
}

// Entry points at the file (and optional symbol) implementing a node.
type Entry struct {
	File   string
	Symbol string
}

// Field is an arbitrary repo-vocabulary field kept verbatim.
type Field struct {
	Key   string
	Value Value
}

// File returns a string entry pointer.
func File(path string) Entry { return Entry{File: path} }

// Symbol returns an object entry pointer { file, symbol }.
func Symbol(file, symbol string) Entry { return Entry{File: file, Symbol: symbol} }

// Document builds an independent, validated canonical document from the map
// literal, preserving declaration order.
func (m Map) Document() (*Document, error) {
	b := NewBuilder()
	if m.Statuses != nil {
		b.Statuses(m.Statuses...)
	}
	for _, label := range m.Labels {
		b.Label(label.Status, label.Text)
	}
	for _, area := range m.Areas {
		target := b.Area(area.Key, area.Name)
		for _, node := range area.Nodes {
			target.Node(node.Key, node.builder())
		}
	}
	return b.Document()
}

// CanonicalJSON builds the document and encodes it as canonical JSON.
func (m Map) CanonicalJSON() ([]byte, error) {
	doc, err := m.Document()
	if err != nil {
		return nil, err
	}
	return doc.CanonicalJSON()
}

func (n Node) builder() *NodeBuilder {
	nb := NewNode()
	if n.Status != "" {
		nb.Status(n.Status)
	}
	if n.Does != "" {
		nb.Does(n.Does)
	}
	if n.Entry.File != "" {
		if n.Entry.Symbol != "" {
			nb.EntrySymbol(n.Entry.File, n.Entry.Symbol)
		} else {
			nb.Entry(n.Entry.File)
		}
	}
	if len(n.Fields) > 0 {
		nb.Field("fields", stringValues(n.Fields))
	}
	if len(n.DependsOn) > 0 {
		nb.DependsOn(n.DependsOn...)
	}
	if n.Expect != "" {
		nb.Expect(n.Expect)
	}
	for _, child := range n.Children {
		nb.Child(child.Key, child.builder())
	}
	for _, extra := range n.Extra {
		nb.Field(extra.Key, extra.Value)
	}
	return nb
}
