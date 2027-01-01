package domaints

import "strings"

// Flat is one flattened node row in depth-first pre-order declaration order.
type Flat struct {
	Key    string
	Area   string
	Depth  int
	Parent string
	Node   *Object
}

// Flatten walks areas, nodes, and children in source declaration order and
// emits one row per node. Duplicate flat keys are kept.
func (d *Document) Flatten() []Flat {
	out := make([]Flat, 0)
	if d == nil || d.root == nil {
		return out
	}
	mapObj := d.mapObject()
	if mapObj == nil {
		return out
	}
	for _, areaMember := range mapObj.Members {
		area, ok := areaMember.Value.(*Object)
		if !ok {
			continue
		}
		nodesValue, ok := area.Get("nodes")
		if !ok {
			continue
		}
		nodes, ok := nodesValue.(*Object)
		if !ok {
			continue
		}
		walkNodes(nodes, []string{areaMember.Key}, areaMember.Key, areaMember.Key, &out)
	}
	return out
}

func walkNodes(nodes *Object, path []string, areaKey, parent string, out *[]Flat) {
	for _, nodeMember := range nodes.Members {
		node, ok := nodeMember.Value.(*Object)
		if !ok {
			continue
		}
		keyPath := make([]string, 0, len(path)+1)
		keyPath = append(keyPath, path...)
		keyPath = append(keyPath, nodeMember.Key)
		key := strings.Join(keyPath, "-")
		*out = append(*out, Flat{
			Key:    key,
			Area:   areaKey,
			Depth:  len(path),
			Parent: parent,
			Node:   node,
		})
		if childrenValue, ok := node.Get("children"); ok {
			if children, ok := childrenValue.(*Object); ok {
				walkNodes(children, keyPath, areaKey, key, out)
			}
		}
	}
}
