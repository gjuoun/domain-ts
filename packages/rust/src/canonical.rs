use crate::dsl::{derive_statuses, Area, FeatureMap};
use crate::gates::js_string;
use serde_json::{Map, Value};

pub const CANONICAL_VERSION: u64 = 1;

pub type Labels = Vec<(String, String)>;

#[derive(Clone, Debug, PartialEq)]
pub struct LoadedCanonical {
    pub map: FeatureMap,
    pub labels: Labels,
    pub statuses: Vec<String>,
}

fn to_canonical_nodes(nodes: &Map<String, Value>) -> Map<String, Value> {
    let mut out = Map::new();
    for (segment, value) in nodes {
        let node = match value {
            Value::Object(map) => map,
            _ => continue,
        };
        let mut canonical = Map::new();
        for (field, field_value) in node {
            if field == "children" {
                if let Value::Object(children) = field_value {
                    canonical.insert(
                        "children".to_string(),
                        Value::Object(to_canonical_nodes(children)),
                    );
                }
                continue;
            }
            canonical.insert(field.clone(), field_value.clone());
        }
        out.insert(segment.clone(), Value::Object(canonical));
    }
    out
}

/// Emit the canonical JSON document for a builder map.
pub fn to_canonical(
    mapping: &FeatureMap,
    labels: Option<&Labels>,
    statuses: Option<&[String]>,
) -> Value {
    let mut map = Map::new();
    for (area_key, area_obj) in &mapping.areas {
        let mut area_out = Map::new();
        area_out.insert("name".to_string(), Value::String(area_obj.name.clone()));
        area_out.insert(
            "nodes".to_string(),
            Value::Object(to_canonical_nodes(&area_obj.nodes)),
        );
        map.insert(area_key.clone(), Value::Object(area_out));
    }
    let status_list = match statuses {
        Some(list) => list.to_vec(),
        None => derive_statuses(mapping),
    };
    let mut doc = Map::new();
    doc.insert("version".to_string(), Value::from(CANONICAL_VERSION));
    doc.insert("map".to_string(), Value::Object(map));
    doc.insert(
        "statuses".to_string(),
        Value::Array(status_list.into_iter().map(Value::String).collect()),
    );
    if let Some(labels) = labels {
        let mut label_map = Map::new();
        for (key, value) in labels {
            label_map.insert(key.clone(), Value::String(value.clone()));
        }
        doc.insert("labels".to_string(), Value::Object(label_map));
    }
    Value::Object(doc)
}

fn from_canonical_nodes(
    raw: Option<&Value>,
    where_path: &str,
) -> Result<Map<String, Value>, String> {
    let raw = match raw {
        Some(Value::Object(map)) => map,
        _ => return Err(format!("canonical map: {where_path} must be an object")),
    };
    let mut out = Map::new();
    for (segment, value) in raw {
        let node = match value {
            Value::Object(map) => map,
            _ => {
                return Err(format!(
                    "canonical map: {where_path}.{segment} must be an object"
                ))
            }
        };
        let mut parsed = Map::new();
        for (field, field_value) in node {
            if field == "children" {
                let children = from_canonical_nodes(
                    Some(field_value),
                    &format!("{where_path}.{segment}.children"),
                )?;
                parsed.insert("children".to_string(), Value::Object(children));
            } else {
                parsed.insert(field.clone(), field_value.clone());
            }
        }
        out.insert(segment.clone(), Value::Object(parsed));
    }
    Ok(out)
}

/// Validate a canonical document and load it, preserving member order.
pub fn from_canonical(doc: &Value) -> Result<LoadedCanonical, String> {
    let raw = match doc {
        Value::Object(map) => map,
        _ => return Err("canonical map: document must be an object".to_string()),
    };
    let version_ok = match raw.get("version") {
        Some(Value::Number(number)) => number.as_f64() == Some(CANONICAL_VERSION as f64),
        _ => false,
    };
    if !version_ok {
        let text = match raw.get("version") {
            Some(value) => js_string(value),
            None => "undefined".to_string(),
        };
        return Err(format!("canonical map: unsupported version {text}"));
    }
    let raw_map = match raw.get("map") {
        Some(Value::Object(map)) => map,
        _ => return Err("canonical map: map must be an object".to_string()),
    };
    let mut areas = Vec::new();
    for (area_key, area_value) in raw_map {
        let area_obj = match area_value {
            Value::Object(map) => map,
            _ => return Err(format!("canonical map: area {area_key} must be an object")),
        };
        let name = match area_obj.get("name") {
            Some(Value::String(name)) => name.clone(),
            _ => area_key.clone(),
        };
        let nodes = from_canonical_nodes(area_obj.get("nodes"), &format!("map.{area_key}.nodes"))?;
        areas.push((area_key.clone(), Area { name, nodes }));
    }
    let mut labels: Labels = Vec::new();
    if let Some(raw_labels) = raw.get("labels") {
        let label_map = match raw_labels {
            Value::Object(map) => map,
            _ => return Err("canonical map: labels must be an object".to_string()),
        };
        for (key, value) in label_map {
            if let Value::String(text) = value {
                labels.push((key.clone(), text.clone()));
            }
        }
    }
    let mapping = FeatureMap { areas };
    let statuses = if let Some(raw_statuses) = raw.get("statuses") {
        let items = match raw_statuses {
            Value::Array(items) => items,
            _ => return Err("canonical map: statuses must be an array of strings".to_string()),
        };
        let mut out = Vec::new();
        for item in items {
            match item {
                Value::String(status) => out.push(status.clone()),
                _ => return Err("canonical map: statuses must be an array of strings".to_string()),
            }
        }
        out
    } else {
        derive_statuses(&mapping)
    };
    Ok(LoadedCanonical {
        map: mapping,
        labels,
        statuses,
    })
}

/// Parse canonical JSON text and validate it.
pub fn parse_canonical(text: &str) -> Result<LoadedCanonical, String> {
    let value: Value = serde_json::from_str(text).map_err(|err| err.to_string())?;
    from_canonical(&value)
}

/// Canonical JSON text: 2-space indent, UTF-8 raw characters, trailing newline.
pub fn stringify_canonical(doc: &Value) -> String {
    let mut text = serde_json::to_string_pretty(doc).expect("canonical JSON serializes");
    text.push('\n');
    text
}