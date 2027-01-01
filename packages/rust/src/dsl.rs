use serde_json::{Map, Value};
use std::collections::HashSet;

/// An area: display name plus ordered segment -> node objects.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Area {
    pub name: String,
    pub nodes: Map<String, Value>,
}

/// The whole feature map: ordered area key -> area.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct FeatureMap {
    pub areas: Vec<(String, Area)>,
}

/// Builder: an area with its ordered nodes object.
pub fn area(name: &str, nodes: Value) -> Area {
    match nodes {
        Value::Object(map) => Area {
            name: name.to_string(),
            nodes: map,
        },
        other => panic!("area nodes must be an object, got {other}"),
    }
}

/// Builder: one node's fields object (kept in declaration order).
pub fn feature(fields: Value) -> Value {
    match fields {
        Value::Object(_) => fields,
        other => panic!("feature fields must be an object, got {other}"),
    }
}

/// Builder: assemble ordered area entries into a feature map.
pub fn define_map(areas: Vec<(&str, Area)>) -> FeatureMap {
    FeatureMap {
        areas: areas
            .into_iter()
            .map(|(key, value)| (key.to_string(), value))
            .collect(),
    }
}

/// De-duplicate preserving first-seen order.
pub fn dedup_statuses(items: impl IntoIterator<Item = String>) -> Vec<String> {
    let mut seen = HashSet::new();
    let mut out = Vec::new();
    for item in items {
        if seen.insert(item.clone()) {
            out.push(item);
        }
    }
    out
}

/// Builder bound to a status vocabulary, like `makeDsl(statuses)`.
pub struct Dsl {
    statuses: Vec<String>,
    known: HashSet<String>,
}

impl Dsl {
    pub fn new(statuses: &[&str]) -> Self {
        let list: Vec<String> = statuses.iter().map(|s| (*s).to_string()).collect();
        let known = list.iter().cloned().collect();
        Self {
            statuses: list,
            known,
        }
    }

    pub fn statuses(&self) -> &[String] {
        &self.statuses
    }

    pub fn area(&self, name: &str, nodes: Value) -> Area {
        area(name, nodes)
    }

    pub fn feature(&self, fields: Value) -> Value {
        feature(fields)
    }

    pub fn define_map(&self, areas: Vec<(&str, Area)>) -> FeatureMap {
        define_map(areas)
    }

    pub fn is_status(&self, value: &str) -> bool {
        self.known.contains(value)
    }
}

pub fn make_dsl(statuses: &[&str]) -> Dsl {
    Dsl::new(statuses)
}

/// One flattened node row.
pub struct Flat<'a> {
    pub key: String,
    pub area: String,
    pub depth: usize,
    pub parent: String,
    pub node: &'a Map<String, Value>,
}

/// Depth-first declaration (pre-order) flatten over areas -> nodes -> children.
pub fn flatten(mapping: &FeatureMap) -> Vec<Flat<'_>> {
    let mut out = Vec::new();
    for (area_key, area_obj) in &mapping.areas {
        walk(&mut out, &area_obj.nodes, area_key, None, area_key, 1);
    }
    out
}

fn walk<'a>(
    out: &mut Vec<Flat<'a>>,
    nodes: &'a Map<String, Value>,
    area_key: &str,
    prefix: Option<&str>,
    parent: &str,
    depth: usize,
) {
    for (segment, value) in nodes {
        let node = match value {
            Value::Object(map) => map,
            _ => continue,
        };
        let key = match prefix {
            Some(prefix) => format!("{prefix}-{segment}"),
            None => format!("{area_key}-{segment}"),
        };
        out.push(Flat {
            key: key.clone(),
            area: area_key.to_string(),
            depth,
            parent: parent.to_string(),
            node,
        });
        if let Some(Value::Object(children)) = node.get("children") {
            walk(out, children, area_key, Some(&key), &key, depth + 1);
        }
    }
}

/// Status vocabulary derived from flatten order when none is explicit.
pub fn derive_statuses(mapping: &FeatureMap) -> Vec<String> {
    dedup_statuses(
        flatten(mapping)
            .into_iter()
            .filter_map(|row| match row.node.get("status") {
                Some(Value::String(status)) => Some(status.clone()),
                _ => None,
            }),
    )
}