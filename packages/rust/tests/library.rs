use domain_ts_rust::{
    area, check, define_map, drift, feature, flatten, from_canonical, list_rows, make_dsl,
    parse_canonical, render, stringify_canonical, to_canonical,
};
use serde_json::{json, Map, Value};
use std::fs;
use std::path::{Path, PathBuf};

fn repo_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
}

fn fixtures_dir() -> PathBuf {
    repo_root().join("conformance").join("fixtures")
}

fn manifest_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

fn flatten_rows(mapping: &domain_ts_rust::FeatureMap) -> Vec<Value> {
    flatten(mapping)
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
        .collect()
}

fn sorted_unique_keys(rows: &[Value]) -> Vec<String> {
    let mut keys: Vec<String> = rows
        .iter()
        .filter_map(|row| row.get("key").and_then(Value::as_str).map(str::to_string))
        .collect();
    keys.sort();
    keys.dedup();
    keys
}

fn strings(values: &[String]) -> Value {
    Value::Array(values.iter().cloned().map(Value::String).collect())
}

#[test]
fn flatten_depth_first_declaration_order() {
    let dsl = make_dsl(&["live", "wip"]);
    let mapping = dsl.define_map(vec![
        (
            "zeta",
            dsl.area(
                "Zeta",
                json!({
                    "second": dsl.feature(json!({"status": "live"})),
                    "first": dsl.feature(json!({
                        "status": "live",
                        "children": {
                            "b": dsl.feature(json!({
                                "status": "live",
                                "children": {"deep": dsl.feature(json!({"status": "live"}))}
                            })),
                            "a": dsl.feature(json!({"status": "live"}))
                        }
                    }))
                }),
            ),
        ),
        (
            "alpha",
            dsl.area(
                "Alpha",
                json!({"only": dsl.feature(json!({"status": "live"}))}),
            ),
        ),
    ]);
    let rows: Vec<(String, String, usize, String)> = flatten(&mapping)
        .into_iter()
        .map(|row| (row.key, row.area, row.depth, row.parent))
        .collect();
    let expected = vec![
        ("zeta-second".to_string(), "zeta".to_string(), 1, "zeta".to_string()),
        ("zeta-first".to_string(), "zeta".to_string(), 1, "zeta".to_string()),
        ("zeta-first-b".to_string(), "zeta".to_string(), 2, "zeta-first".to_string()),
        (
            "zeta-first-b-deep".to_string(),
            "zeta".to_string(),
            3,
            "zeta-first-b".to_string(),
        ),
        ("zeta-first-a".to_string(), "zeta".to_string(), 2, "zeta-first".to_string()),
        ("alpha-only".to_string(), "alpha".to_string(), 1, "alpha".to_string()),
    ];
    assert_eq!(rows, expected);
}

#[test]
fn flatten_keeps_duplicate_keys() {
    let mapping = define_map(vec![(
        "a",
        area(
            "A",
            json!({
                "b-c": feature(json!({"status": "live", "entry": "x", "expect": "ok"})),
                "b": feature(json!({
                    "status": "live",
                    "entry": "y",
                    "expect": "ok",
                    "children": {
                        "c": feature(json!({"status": "live", "entry": "z", "expect": "ok"}))
                    }
                }))
            }),
        ),
    )]);
    let keys: Vec<String> = flatten(&mapping).into_iter().map(|row| row.key).collect();
    assert_eq!(keys, vec!["a-b-c", "a-b", "a-b-c"]);
    let problems = check(&mapping, Some(&["live".to_string()]));
    assert_eq!(problems, vec!["duplicate key: a-b-c"]);
}

#[test]
fn native_builder_round_trips_through_canonical_json() {
    let mapping = define_map(vec![(
        "store",
        area(
            "Store",
            json!({
                "home": feature(json!({
                    "status": "live",
                    "does": "landing page",
                    "entry": "packages/rust/README.md",
                    "expect": "the page renders"
                })),
                "catalog": feature(json!({
                    "status": "wip",
                    "entry": {"file": "packages/rust/README.md", "symbol": "Tier1"},
                    "dependsOn": ["store-home"],
                    "expect": "filters narrow the grid",
                    "children": {
                        "filter": feature(json!({
                            "status": "live",
                            "entry": "packages/rust/README.md",
                            "expect": "salmon keeps only salmon"
                        }))
                    }
                }))
            }),
        ),
    )]);
    let labels = vec![
        ("live".to_string(), "\u{53ef}\u{7528}".to_string()),
        ("wip".to_string(), "\u{8fdb}\u{884c}\u{4e2d}".to_string()),
    ];
    let statuses = vec!["live".to_string(), "wip".to_string()];
    let doc = to_canonical(&mapping, Some(&labels), Some(&statuses));
    assert_eq!(doc["version"], json!(1));
    assert_eq!(doc["statuses"], json!(["live", "wip"]));
    assert_eq!(doc["labels"], json!({"live": "\u{53ef}\u{7528}", "wip": "\u{8fdb}\u{884c}\u{4e2d}"}));
    let top_keys: Vec<&str> = doc.as_object().unwrap().keys().map(String::as_str).collect();
    assert_eq!(top_keys, vec!["version", "map", "statuses", "labels"]);
    let map_keys: Vec<&str> = doc["map"].as_object().unwrap().keys().map(String::as_str).collect();
    assert_eq!(map_keys, vec!["store"]);
    let node_keys: Vec<&str> = doc["map"]["store"]["nodes"]
        .as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(node_keys, vec!["home", "catalog"]);
    let catalog_keys: Vec<&str> = doc["map"]["store"]["nodes"]["catalog"]
        .as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(
        catalog_keys,
        vec!["status", "entry", "dependsOn", "expect", "children"]
    );

    let text = stringify_canonical(&doc);
    assert!(text.ends_with('\n'));
    assert!(text.contains("\u{53ef}\u{7528}"));

    let loaded = parse_canonical(&text).unwrap();
    assert_eq!(loaded.labels, labels);
    assert_eq!(loaded.statuses, vec!["live", "wip"]);
    assert_eq!(
        flatten(&loaded.map).len(),
        flatten(&mapping).len()
    );
    assert_eq!(
        check(&loaded.map, Some(&loaded.statuses)),
        check(&mapping, Some(&statuses))
    );
    assert_eq!(
        drift(&loaded.map, &repo_root().to_string_lossy()),
        drift(&mapping, &repo_root().to_string_lossy())
    );
    assert!(drift(&loaded.map, &repo_root().to_string_lossy()).is_empty());
    assert_eq!(render(&loaded.map, &labels), render(&mapping, &labels));
    assert_eq!(from_canonical(&doc).unwrap(), loaded);
}

#[test]
fn canonical_rejects_invalid_documents_with_specified_messages() {
    let cases: Vec<(Value, &str)> = vec![
        (json!([]), "canonical map: document must be an object"),
        (json!({"version": 2, "map": {}}), "canonical map: unsupported version 2"),
        (json!({"version": 1, "map": []}), "canonical map: map must be an object"),
        (
            json!({"version": 1, "map": {"a": {"name": "A", "nodes": []}}}),
            "canonical map: map.a.nodes must be an object",
        ),
        (
            json!({"version": 1, "map": {"a": {"name": "A", "nodes": {"x": 1}}}}),
            "canonical map: map.a.nodes.x must be an object",
        ),
        (
            json!({"version": 1, "map": {}, "labels": null}),
            "canonical map: labels must be an object",
        ),
        (
            json!({"version": 1, "map": {}, "statuses": [1]}),
            "canonical map: statuses must be an array of strings",
        ),
    ];
    for (doc, expected) in cases {
        let err = from_canonical(&doc).unwrap_err();
        assert_eq!(err, expected);
    }
}

#[test]
fn absent_statuses_are_derived_in_flatten_order() {
    let doc = json!({
        "version": 1,
        "map": {
            "a": {
                "name": "A",
                "nodes": {
                    "x": {"status": "wip", "entry": "src/x.ts", "expect": "x"},
                    "y": {"status": "live", "entry": "src/y.ts", "expect": "y"},
                    "z": {
                        "status": "wip",
                        "entry": "src/z.ts",
                        "expect": "z",
                        "children": {
                            "c": {"status": "stub", "entry": "src/c.ts", "expect": "c"}
                        }
                    }
                }
            }
        }
    });
    let loaded = from_canonical(&doc).unwrap();
    assert_eq!(loaded.statuses, vec!["wip", "live", "stub"]);
    assert!(loaded.labels.is_empty());
}

#[test]
fn key_order_and_unknown_fields_survive_round_trip() {
    let text = "{\n  \"version\": 1,\n  \"map\": {\n    \"z\": {\n      \"name\": \"Zed\",\n      \"nodes\": {\n        \"second\": {\n          \"status\": \"live\",\n          \"entry\": \"src/b.ts\",\n          \"custom\": {\"b\": 2, \"a\": [1, {\"y\": true, \"x\": null}]},\n          \"expect\": \"ok\"\n        },\n        \"first\": {\"status\": \"live\", \"entry\": \"src/a.ts\", \"expect\": \"ok\"}\n      }\n    },\n    \"a\": {\"name\": \"A\", \"nodes\": {}}\n  },\n  \"statuses\": [\"live\"]\n}\n";
    let loaded = parse_canonical(text).unwrap();
    let area_keys: Vec<&str> = loaded.map.areas.iter().map(|(key, _)| key.as_str()).collect();
    assert_eq!(area_keys, vec!["z", "a"]);
    let z_nodes = &loaded.map.areas[0].1.nodes;
    let node_keys: Vec<&str> = z_nodes.keys().map(String::as_str).collect();
    assert_eq!(node_keys, vec!["second", "first"]);
    let second = z_nodes["second"].as_object().unwrap();
    let custom_keys: Vec<&str> = second["custom"]
        .as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(custom_keys, vec!["b", "a"]);
    let nested_keys: Vec<&str> = second["custom"]["a"][1]
        .as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(nested_keys, vec!["y", "x"]);

    let dumped = stringify_canonical(&to_canonical(&loaded.map, None, Some(&loaded.statuses)));
    assert!(dumped.contains("\"custom\": {"));
    let b_index = dumped.find("\"b\": 2").unwrap();
    let a_index = dumped.find("\"a\": [").unwrap();
    assert!(b_index < a_index);
    let reparsed = parse_canonical(&dumped).unwrap();
    let reparsed_area_keys: Vec<&str> = reparsed.map.areas.iter().map(|(key, _)| key.as_str()).collect();
    assert_eq!(reparsed_area_keys, vec!["z", "a"]);
    let reparsed_node_keys: Vec<&str> = reparsed.map.areas[0]
        .1
        .nodes
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(reparsed_node_keys, vec!["second", "first"]);
}

#[test]
fn tier1_fixtures_match_expected() {
    let dir = fixtures_dir();
    let names = ["drift", "empty", "order", "problems", "valid"];
    for name in names {
        let input = fs::read_to_string(dir.join(format!("{name}.json"))).unwrap();
        let expected_text =
            fs::read_to_string(dir.join(format!("{name}.expected.json"))).unwrap();
        let expected: Value = serde_json::from_str(&expected_text).unwrap();
        let loaded = parse_canonical(&input).unwrap();
        let rows = flatten_rows(&loaded.map);
        let keys = sorted_unique_keys(&rows);
        let mut problems = check(&loaded.map, Some(&loaded.statuses));
        problems.sort();
        let fixture_repo = dir.join(format!("{name}.repo"));
        let repo = if fixture_repo.exists() {
            fixture_repo
        } else {
            dir.join("empty.repo")
        };
        let mut drift_problems = drift(&loaded.map, &repo.to_string_lossy());
        drift_problems.sort();

        assert_eq!(Value::Array(rows), expected["flatten"], "flatten {name}");
        assert_eq!(strings(&keys), expected["keys"], "keys {name}");
        assert_eq!(strings(&problems), expected["check"], "check {name}");
        assert_eq!(strings(&drift_problems), expected["drift"], "drift {name}");
    }
}

#[test]
fn problems_problem_strings_are_byte_identical_and_ordered() {
    let input = fs::read_to_string(fixtures_dir().join("problems.json")).unwrap();
    let loaded = parse_canonical(&input).unwrap();
    assert_eq!(
        check(&loaded.map, Some(&loaded.statuses)),
        vec![
            "duplicate key: alpha-node-sub",
            "illegal status: alpha-node-sub = bogus",
            "missing expect: alpha-node-sub",
            "missing entry: alpha-broken",
            "missing expect: alpha-broken",
            "missing entry: alpha-noentry",
            "dangling dependsOn: alpha-dep -> alpha-ghost",
        ]
    );
    assert_eq!(
        drift(&loaded.map, &fixtures_dir().join("problems.repo").to_string_lossy()),
        vec!["missing entry file: alpha-node-sub -> src/missing.ts"]
    );
}

fn assert_render_and_list_goldens(json_path: &Path, golden_dir: &Path, stem: &str) {
    let text = fs::read_to_string(json_path).unwrap();
    let loaded = parse_canonical(&text).unwrap();
    let rendered = format!("{}\n", render(&loaded.map, &loaded.labels));
    let expected_render = fs::read_to_string(golden_dir.join(format!("{stem}.render.txt"))).unwrap();
    assert_eq!(rendered, expected_render, "render {stem}");
    let listed = format!(
        "{}\n",
        list_rows(&loaded.map, &loaded.labels, None).join("\n")
    );
    let expected_list = fs::read_to_string(golden_dir.join(format!("{stem}.list.txt"))).unwrap();
    assert_eq!(listed, expected_list, "list {stem}");
}

#[test]
fn render_and_list_match_reference_goldens() {
    let golden = manifest_dir().join("tests").join("golden");
    assert_render_and_list_goldens(&fixtures_dir().join("valid.json"), &golden, "valid");
    assert_render_and_list_goldens(
        &manifest_dir().join("examples").join("sample.json"),
        &golden,
        "sample",
    );
}

#[test]
fn check_matches_js_coercion_for_depends_on_and_numeric_status() {
    let mapping = define_map(vec![(
        "a",
        area(
            "A",
            json!({
                "x": feature(json!({
                    "status": "live",
                    "entry": "src/x.ts",
                    "expect": "x",
                    "dependsOn": "zz"
                })),
                "y": feature(json!({
                    "status": 1e-7,
                    "entry": "src/y.ts",
                    "expect": "y"
                })),
                "z": feature(json!({
                    "status": 1e21,
                    "entry": "src/z.ts",
                    "expect": "z"
                })),
                "w": feature(json!({
                    "status": -0.0,
                    "entry": "src/w.ts",
                    "expect": "w"
                })),
                "o": feature(json!({
                    "status": "live",
                    "entry": "src/o.ts",
                    "expect": "o",
                    "dependsOn": {"x": 1}
                }))
            }),
        ),
    )]);
    let problems = check(&mapping, Some(&["live".to_string()]));
    assert_eq!(
        problems,
        vec![
            "illegal status: a-y = 1e-7",
            "illegal status: a-z = 1e+21",
            "illegal status: a-w = 0",
            "dangling dependsOn: a-x -> z",
            "dangling dependsOn: a-x -> z",
            "dangling dependsOn: a-o -> [object Object]",
        ]
    );
}

#[test]
fn sample_json_is_accepted_by_check_and_drift() {
    let sample = manifest_dir().join("examples").join("sample.json");
    let loaded = parse_canonical(&fs::read_to_string(sample).unwrap()).unwrap();
    assert_eq!(loaded.statuses, vec!["live", "wip"]);
    assert_eq!(
        loaded.labels,
        vec![
            ("live".to_string(), "\u{53ef}\u{7528}".to_string()),
            ("wip".to_string(), "\u{8fdb}\u{884c}\u{4e2d}".to_string()),
        ]
    );
    assert!(check(&loaded.map, Some(&loaded.statuses)).is_empty());
    let repo = manifest_dir().join("examples").join("sample.repo");
    assert!(drift(&loaded.map, &repo.to_string_lossy()).is_empty());
}