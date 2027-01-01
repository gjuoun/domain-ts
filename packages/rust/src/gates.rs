use crate::canonical::Labels;
use crate::dsl::{derive_statuses, flatten, FeatureMap, Flat};
use serde_json::{Map, Value};
use std::collections::HashSet;
use std::path::PathBuf;

pub(crate) fn js_number(number: &serde_json::Number) -> String {
    if let Some(value) = number.as_i64() {
        return value.to_string();
    }
    if let Some(value) = number.as_u64() {
        return value.to_string();
    }
    let value = number.as_f64().unwrap_or(f64::NAN);
    if value.is_nan() {
        return "NaN".to_string();
    }
    if value.is_infinite() {
        return if value > 0.0 {
            "Infinity".to_string()
        } else {
            "-Infinity".to_string()
        };
    }
    if value == 0.0 {
        return "0".to_string();
    }
    let sign = if value < 0.0 { "-" } else { "" };
    let scientific = format!("{:e}", value.abs());
    let (mantissa, exponent_text) = scientific.split_once('e').unwrap_or((&scientific, "0"));
    let mut exponent: i32 = exponent_text.parse().unwrap_or(0);
    let mut raw_digits = String::new();
    if let Some((int_part, frac_part)) = mantissa.split_once('.') {
        raw_digits.push_str(int_part);
        raw_digits.push_str(frac_part);
        exponent -= frac_part.len() as i32;
    } else {
        raw_digits.push_str(mantissa);
    }
    let digits = raw_digits.trim_start_matches('0').to_string();
    if digits.is_empty() {
        return "0".to_string();
    }
    let trimmed = digits.trim_end_matches('0').to_string();
    exponent += (digits.len() - trimmed.len()) as i32;
    let k = trimmed.len() as i32;
    let n = k + exponent;
    let body = if k <= n && n <= 21 {
        format!("{}{}", trimmed, "0".repeat((n - k) as usize))
    } else if 0 < n && n <= 21 {
        format!("{}.{}", &trimmed[..n as usize], &trimmed[n as usize..])
    } else if -6 < n && n <= 0 {
        format!("0.{}{}", "0".repeat((-n) as usize), trimmed)
    } else {
        let exp = n - 1;
        let mantissa_text = if k == 1 {
            trimmed.clone()
        } else {
            format!("{}.{}", &trimmed[..1], &trimmed[1..])
        };
        format!(
            "{}e{}{}",
            mantissa_text,
            if exp >= 0 { "+" } else { "-" },
            exp.abs()
        )
    };
    format!("{sign}{body}")
}

/// JavaScript `String(value)` for JSON values (used in problem strings).
pub(crate) fn js_string(value: &Value) -> String {
    match value {
        Value::Null => "null".to_string(),
        Value::Bool(value) => value.to_string(),
        Value::Number(number) => js_number(number),
        Value::String(text) => text.clone(),
        Value::Array(items) => items
            .iter()
            .map(|item| match item {
                Value::Null => String::new(),
                other => js_string(other),
            })
            .collect::<Vec<_>>()
            .join(","),
        Value::Object(_) => "[object Object]".to_string(),
    }
}

fn js_truthy(value: Option<&Value>) -> bool {
    match value {
        None | Some(Value::Null) => false,
        Some(Value::Bool(value)) => *value,
        Some(Value::Number(number)) => number.as_f64().map(|f| f != 0.0 && !f.is_nan()).unwrap_or(false),
        Some(Value::String(text)) => !text.is_empty(),
        Some(Value::Array(_)) | Some(Value::Object(_)) => true,
    }
}

fn is_empty(value: Option<&Value>) -> bool {
    match value {
        None | Some(Value::Null) => true,
        Some(Value::String(text)) => text.is_empty(),
        Some(Value::Array(items)) => items.is_empty(),
        _ => false,
    }
}

fn missing_expect(value: Option<&Value>) -> bool {
    match value {
        None | Some(Value::Null) => true,
        Some(Value::Bool(value)) => !*value,
        Some(Value::Number(number)) => number
            .as_f64()
            .map(|f| f == 0.0 || f.is_nan())
            .unwrap_or(false),
        Some(Value::String(text)) => text.is_empty(),
        _ => false,
    }
}

/// Tier1 structure gate; problem strings are byte-identical to the reference.
pub fn check(mapping: &FeatureMap, statuses: Option<&[String]>) -> Vec<String> {
    let rows = flatten(mapping);
    let vocabulary = match statuses {
        Some(list) => list.to_vec(),
        None => derive_statuses(mapping),
    };
    let known: HashSet<&str> = vocabulary.iter().map(|status| status.as_str()).collect();
    let mut problems = Vec::new();
    let mut keys: HashSet<String> = HashSet::new();
    for row in &rows {
        if keys.contains(&row.key) {
            problems.push(format!("duplicate key: {}", row.key));
        }
        keys.insert(row.key.clone());
        let status = row.node.get("status");
        let status_ok = matches!(status, Some(Value::String(text)) if known.contains(text.as_str()));
        if !status_ok {
            let text = match status {
                Some(value) => js_string(value),
                None => "undefined".to_string(),
            };
            problems.push(format!("illegal status: {} = {}", row.key, text));
        }
        if is_empty(row.node.get("entry")) {
            problems.push(format!("missing entry: {}", row.key));
        }
        if missing_expect(row.node.get("expect")) {
            problems.push(format!("missing expect: {}", row.key));
        }
    }
    if rows.is_empty() {
        problems.push("empty map: no nodes".to_string());
    }
    for row in &rows {
        match row.node.get("dependsOn") {
            None | Some(Value::Null) => {}
            Some(Value::Array(dependencies)) => {
                for dependency in dependencies {
                    let known_dependency =
                        matches!(dependency, Value::String(text) if keys.contains(text.as_str()));
                    if !known_dependency {
                        problems.push(format!(
                            "dangling dependsOn: {} -> {}",
                            row.key,
                            js_string(dependency)
                        ));
                    }
                }
            }
            Some(Value::String(text)) => {
                for ch in text.chars() {
                    let single = ch.to_string();
                    if !keys.contains(&single) {
                        problems.push(format!("dangling dependsOn: {} -> {}", row.key, single));
                    }
                }
            }
            Some(other) => {
                problems.push(format!(
                    "dangling dependsOn: {} -> {}",
                    row.key,
                    js_string(other)
                ));
            }
        }
    }
    problems
}

fn file_of(value: Option<&Value>) -> Option<&str> {
    match value {
        Some(Value::String(text)) => Some(text.as_str()),
        Some(Value::Object(map)) => match map.get("file") {
            Some(Value::String(text)) => Some(text.as_str()),
            _ => None,
        },
        _ => None,
    }
}

fn home_dir() -> String {
    std::env::var("HOME")
        .or_else(|_| std::env::var("USERPROFILE"))
        .unwrap_or_default()
}

fn expand_home(path: &str) -> String {
    if path == "~" {
        return home_dir();
    }
    if let Some(rest) = path.strip_prefix("~/") {
        return format!("{}/{}", home_dir(), rest);
    }
    path.to_string()
}

fn normalize_path(path: &str) -> String {
    let absolute = path.starts_with('/');
    let mut parts: Vec<&str> = Vec::new();
    for component in path.split('/') {
        match component {
            "" | "." => {}
            ".." => {
                if let Some(last) = parts.last() {
                    if *last != ".." {
                        parts.pop();
                        continue;
                    }
                }
                if !absolute {
                    parts.push("..");
                }
            }
            other => parts.push(other),
        }
    }
    let joined = parts.join("/");
    if absolute {
        format!("/{joined}")
    } else if joined.is_empty() {
        ".".to_string()
    } else {
        joined
    }
}

fn join_path(root: &str, file: &str) -> PathBuf {
    let combined = format!("{}/{}", root, file.trim_start_matches('/'));
    PathBuf::from(normalize_path(&combined))
}

/// Tier1 pointer gate: every `entry` file exists under the repo root.
pub fn drift(mapping: &FeatureMap, repo: &str) -> Vec<String> {
    let root = expand_home(repo);
    let mut out = Vec::new();
    for row in flatten(mapping) {
        if let Some(file) = file_of(row.node.get("entry")) {
            if !file.is_empty() && !join_path(&root, file).exists() {
                out.push(format!("missing entry file: {} -> {}", row.key, file));
            }
        }
    }
    out
}

fn pointer_text(value: &Value) -> Option<String> {
    match value {
        Value::String(text) => Some(text.clone()),
        Value::Object(map) => {
            if let Some(file_value) = map.get("file") {
                let symbol = map.get("symbol");
                if js_truthy(symbol) {
                    let left = match file_value {
                        Value::String(text) => text.clone(),
                        other => js_string(other),
                    };
                    let right = match symbol {
                        Some(Value::String(text)) => text.clone(),
                        Some(other) => js_string(other),
                        None => String::new(),
                    };
                    return Some(format!("{left}#{right}"));
                }
                return match file_value {
                    Value::Null => None,
                    Value::String(text) => Some(text.clone()),
                    other => Some(js_string(other)),
                };
            }
            if js_truthy(map.get("method")) {
                let method = map.get("method").map(|value| match value {
                    Value::String(text) => text.clone(),
                    other => js_string(other),
                });
                let path = match map.get("path") {
                    Some(Value::String(text)) => text.clone(),
                    Some(other) => js_string(other),
                    None => "undefined".to_string(),
                };
                return Some(format!("{} {path}", method.unwrap_or_default()));
            }
            match map.get("path") {
                None | Some(Value::Null) => None,
                Some(Value::String(text)) => Some(text.clone()),
                Some(other) => Some(js_string(other)),
            }
        }
        _ => None,
    }
}

fn inline_value(value: &Value) -> String {
    match value {
        Value::Null => "null".to_string(),
        Value::String(text) => text.clone(),
        Value::Bool(_) | Value::Number(_) => js_string(value),
        Value::Array(items) => items
            .iter()
            .map(inline_value)
            .collect::<Vec<_>>()
            .join(" \u{00b7} "),
        Value::Object(map) => map
            .iter()
            .map(|(key, item)| format!("{key}: {}", inline_value(item)))
            .collect::<Vec<_>>()
            .join(" \u{00b7} "),
    }
}

fn field_lines(name: &str, value: &Value, indent: &str) -> Vec<String> {
    let pad = format!("{indent}  ");
    let is_object = |item: &Value| matches!(item, Value::Object(_) | Value::Array(_));
    if let Value::Array(items) = value {
        if items.iter().any(is_object) {
            let mut lines = vec![format!("{pad}- {name}:")];
            for item in items {
                lines.push(format!("{pad}  - {}", inline_value(item)));
            }
            return lines;
        }
    }
    let text = inline_value(value);
    let mut parts = text.split('\n');
    let first = parts.next().unwrap_or("");
    let mut lines = vec![format!("{pad}- {name}: {first}")];
    for line in parts {
        lines.push(format!("{pad}  {line}"));
    }
    lines
}

fn label_for(labels: &Labels, status: &str) -> String {
    labels
        .iter()
        .find(|(key, _)| key == status)
        .map(|(_, value)| value.clone())
        .unwrap_or_else(|| status.to_string())
}

fn node_lines(row: &Flat<'_>, labels: &Labels, indent: &str, with_children: bool) -> Vec<String> {
    let node: &Map<String, Value> = row.node;
    let status = match node.get("status") {
        None | Some(Value::Null) => String::new(),
        Some(value) => js_string(value),
    };
    let mut lines = vec![format!(
        "{indent}- `{}` [{}]",
        row.key,
        label_for(labels, &status)
    )];
    for (name, value) in node {
        if name == "status" || name == "children" {
            continue;
        }
        if name == "entry" {
            if let Some(entry) = pointer_text(value) {
                if !entry.is_empty() {
                    lines.push(format!("{indent}  - entry: {entry}"));
                }
            }
            continue;
        }
        lines.extend(field_lines(name, value, indent));
    }
    if with_children {
        if let Some(Value::Object(children)) = node.get("children") {
            let kids: Vec<String> = children
                .keys()
                .map(|segment| format!("{}-{segment}", row.key))
                .collect();
            if !kids.is_empty() {
                lines.push(format!(
                    "{indent}  - children: {}",
                    kids.join(" \u{00b7} ")
                ));
            }
        }
    }
    lines
}

/// Markdown view of the map with every field in declaration order.
pub fn render(mapping: &FeatureMap, labels: &Labels) -> String {
    let mut lines: Vec<String> = vec![
        "# feature map (generated \u{2014} do not edit)".to_string(),
        String::new(),
    ];
    let mut current_area = String::new();
    for row in flatten(mapping) {
        if row.area != current_area {
            current_area = row.area.clone();
            let name = mapping
                .areas
                .iter()
                .find(|(key, _)| key == &current_area)
                .map(|(_, area_obj)| area_obj.name.as_str())
                .unwrap_or("");
            if lines.last().map(|line| !line.is_empty()).unwrap_or(false) {
                lines.push(String::new());
            }
            if !name.is_empty() && name != current_area {
                lines.push(format!("## {} \u{2014} {name}", current_area));
            } else {
                lines.push(format!("## {current_area}"));
            }
            lines.push(String::new());
        }
        let indent = "  ".repeat(row.depth.saturating_sub(1));
        lines.extend(node_lines(&row, labels, &indent, false));
    }
    lines.join("\n")
}

fn one_line(text: &str, max_len: usize) -> String {
    let flat = text.split_whitespace().collect::<Vec<_>>().join(" ");
    let chars: Vec<char> = flat.chars().collect();
    if chars.len() > max_len {
        let mut out: String = chars[..max_len - 1].iter().collect();
        out.push('\u{2026}');
        out
    } else {
        flat
    }
}

/// One-line summary used by `list`: `key [label] — does`.
pub fn summary(row: &Flat<'_>, labels: &Labels) -> String {
    let status = match row.node.get("status") {
        None | Some(Value::Null) => String::new(),
        Some(value) => js_string(value),
    };
    let text = match row.node.get("does") {
        Some(Value::String(text)) => text.clone(),
        _ => match row.node.get("expect") {
            Some(Value::String(text)) => text.clone(),
            _ => String::new(),
        },
    };
    let mut line = format!("{} [{}]", row.key, label_for(labels, &status));
    if !text.is_empty() {
        line.push_str(" \u{2014} ");
        line.push_str(&one_line(&text, 120));
    }
    line
}

/// `list` rows, optionally filtered by exact status.
pub fn list_rows(mapping: &FeatureMap, labels: &Labels, status: Option<&str>) -> Vec<String> {
    flatten(mapping)
        .iter()
        .filter(|row| match status {
            None => true,
            Some("") => true,
            Some(filter) => matches!(row.node.get("status"), Some(Value::String(text)) if text == filter),
        })
        .map(|row| summary(row, labels))
        .collect()
}