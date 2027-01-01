use domain_ts_rust::{check, drift, flatten, parse_canonical};
use serde_json::{Map, Value};
use std::env;
use std::fs;
use std::path::PathBuf;
use std::process;

fn fixtures_dir() -> PathBuf {
    if let Some(arg) = env::args().nth(1) {
        return PathBuf::from(arg);
    }
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("conformance")
        .join("fixtures")
}

fn dumps(value: &Value) -> String {
    serde_json::to_string(value).unwrap_or_else(|_| "null".to_string())
}

fn diff(label: &str, actual: &Value, expected: &Value) -> String {
    format!(
        "{label}\n  expected: {}\n  actual:   {}",
        dumps(expected),
        dumps(actual)
    )
}

fn strings(values: &[String]) -> Value {
    Value::Array(values.iter().cloned().map(Value::String).collect())
}

fn main() {
    let dir = fixtures_dir();
    let entries = match fs::read_dir(&dir) {
        Ok(entries) => entries,
        Err(err) => {
            eprintln!("failed to read {}: {err}", dir.display());
            process::exit(1);
        }
    };
    let mut names: Vec<String> = Vec::new();
    for entry in entries {
        let entry = match entry {
            Ok(entry) => entry,
            Err(_) => continue,
        };
        let file_name = entry.file_name().to_string_lossy().into_owned();
        if file_name.ends_with(".json") && !file_name.ends_with(".expected.json") {
            names.push(file_name);
        }
    }
    names.sort();
    if names.is_empty() {
        eprintln!("no conformance fixtures found in {}", dir.display());
        process::exit(1);
    }
    let empty_repo = dir.join("empty.repo");
    let mut failed = 0usize;
    for file in &names {
        let name = file.trim_end_matches(".json");
        let mut failures: Vec<String> = Vec::new();
        let input_text = match fs::read_to_string(dir.join(file)) {
            Ok(text) => text,
            Err(err) => {
                eprintln!("FAIL {name}: {err}");
                failed += 1;
                continue;
            }
        };
        let expected_text = match fs::read_to_string(dir.join(format!("{name}.expected.json"))) {
            Ok(text) => text,
            Err(err) => {
                eprintln!("FAIL {name}: {err}");
                failed += 1;
                continue;
            }
        };
        let expected: Value = match serde_json::from_str(&expected_text) {
            Ok(value) => value,
            Err(err) => {
                eprintln!("FAIL {name}: {err}");
                failed += 1;
                continue;
            }
        };
        let loaded = match parse_canonical(&input_text) {
            Ok(loaded) => loaded,
            Err(err) => {
                eprintln!("FAIL {name}: {err}");
                failed += 1;
                continue;
            }
        };
        let flat_rows = flatten(&loaded.map);
        let rows: Vec<Value> = flat_rows
            .iter()
            .map(|row| {
                let mut object = Map::new();
                object.insert("key".to_string(), Value::String(row.key.clone()));
                object.insert("area".to_string(), Value::String(row.area.clone()));
                object.insert(
                    "depth".to_string(),
                    Value::Number(serde_json::Number::from(row.depth as u64)),
                );
                object.insert("parent".to_string(), Value::String(row.parent.clone()));
                Value::Object(object)
            })
            .collect();
        let mut keys: Vec<String> = flat_rows.iter().map(|row| row.key.clone()).collect();
        keys.sort();
        keys.dedup();
        let mut check_problems = check(&loaded.map, Some(&loaded.statuses));
        check_problems.sort();
        let fixture_repo = dir.join(format!("{name}.repo"));
        let repo = if fixture_repo.exists() {
            fixture_repo
        } else {
            empty_repo.clone()
        };
        let repo_text = repo.to_string_lossy().into_owned();
        let mut drift_problems = drift(&loaded.map, &repo_text);
        drift_problems.sort();

        let rows_value = Value::Array(rows);
        let keys_value = strings(&keys);
        let check_value = strings(&check_problems);
        let drift_value = strings(&drift_problems);

        let expected_flatten = expected.get("flatten").cloned().unwrap_or(Value::Null);
        let expected_keys = expected.get("keys").cloned().unwrap_or(Value::Null);
        let expected_check = expected.get("check").cloned().unwrap_or(Value::Null);
        let expected_drift = expected.get("drift").cloned().unwrap_or(Value::Null);

        if rows_value != expected_flatten {
            failures.push(diff("flatten", &rows_value, &expected_flatten));
        }
        if keys_value != expected_keys {
            failures.push(diff("keys", &keys_value, &expected_keys));
        }
        if check_value != expected_check {
            failures.push(diff("check", &check_value, &expected_check));
        }
        if drift_value != expected_drift {
            failures.push(diff("drift", &drift_value, &expected_drift));
        }

        if failures.is_empty() {
            println!(
                "ok {name} (rows={}, keys={}, check={}, drift={})",
                flat_rows.len(),
                keys.len(),
                check_problems.len(),
                drift_problems.len()
            );
        } else {
            failed += 1;
            eprintln!("FAIL {name}");
            for failure in failures {
                eprintln!("  {}", failure.replace('\n', "\n  "));
            }
        }
    }
    if failed > 0 {
        eprintln!("{failed}/{} fixture(s) failed", names.len());
        process::exit(1);
    }
    println!(
        "ok: {} Rust Tier1 fixtures match expected (sorted problems, keys set)",
        names.len()
    );
}