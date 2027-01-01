use domain_ts_rust::{
    check, drift, flatten, list_rows, parse_canonical, render, VERSION,
};
use serde_json::{Map, Value};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::Path;
use std::process;

const USAGE: &str = "domain-ts-rust \u{2014} feature map as a typed domain language

usage: domain-ts-rust <command> --map docs/features/map.json [--repo .]

commands:
  render              print the generated markdown view (every field)
  check               structure gate: status, entry, expect, dangling dependsOn
  drift               pointer gate: every entry file exists
  flatten             print the flattened rows as JSON
  list                every key: key [status] \u{2014} does (--status <s> filters)

options:
  --map <path>        canonical JSON map (default docs/features/map.json)
  --repo <path>       repo root for drift (default .)
  --statuses <a,b>    status vocabulary override
  --status <s>        status filter for list
  --version, -v       print the package version
  --help, -h          print this help
";

const VALUE_FLAGS: [&str; 4] = ["--map", "--repo", "--statuses", "--status"];

fn absolute(path: &str) -> String {
    let candidate = Path::new(path);
    if candidate.is_absolute() {
        return path.to_string();
    }
    match env::current_dir() {
        Ok(cwd) => cwd.join(candidate).to_string_lossy().into_owned(),
        Err(_) => path.to_string(),
    }
}

fn parse_flags(args: &[String]) -> (HashMap<String, String>, Vec<String>) {
    let mut flags = HashMap::new();
    let mut positional = Vec::new();
    let mut index = 0;
    while index < args.len() {
        let arg = &args[index];
        if VALUE_FLAGS.contains(&arg.as_str()) {
            if index + 1 < args.len() {
                flags.insert(arg.clone(), args[index + 1].clone());
                index += 2;
            } else {
                index += 1;
            }
            continue;
        }
        if arg.starts_with("--") {
            flags.insert(arg.clone(), "true".to_string());
        } else {
            positional.push(arg.clone());
        }
        index += 1;
    }
    (flags, positional)
}

fn main() {
    process::exit(run());
}

fn run() -> i32 {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.iter().any(|arg| arg == "--help" || arg == "-h") || args.first().map(|a| a == "help").unwrap_or(false) {
        print!("{USAGE}");
        return 0;
    }
    if args.iter().any(|arg| arg == "--version" || arg == "-v") {
        println!("{VERSION}");
        return 0;
    }

    let (flags, positional) = parse_flags(&args);
    let sub = positional.first().map(String::as_str).unwrap_or("render");
    let map_path = absolute(
        flags
            .get("--map")
            .map(String::as_str)
            .unwrap_or("docs/features/map.json"),
    );
    let repo_path = flags
        .get("--repo")
        .cloned()
        .unwrap_or_else(|| ".".to_string());

    if !["render", "check", "drift", "flatten", "list"].contains(&sub) {
        eprintln!("unknown subcommand: {sub} (render | check | drift | flatten | list)");
        return 1;
    }
    if !Path::new(&map_path).exists() {
        eprintln!("map not found: {map_path}");
        eprintln!("pass --map <path> to the canonical JSON map");
        return 1;
    }
    let text = match fs::read_to_string(&map_path) {
        Ok(text) => text,
        Err(err) => {
            eprintln!("invalid canonical map: {map_path}: {err}");
            return 1;
        }
    };
    let loaded = match parse_canonical(&text) {
        Ok(loaded) => loaded,
        Err(err) => {
            eprintln!("invalid canonical map: {map_path}: {err}");
            return 1;
        }
    };

    let vocabulary: Vec<String> = match flags.get("--statuses") {
        Some(raw) if !raw.is_empty() => raw.split(',').map(|part| part.trim().to_string()).collect(),
        _ => loaded.statuses.clone(),
    };

    match sub {
        "render" => {
            println!("{}", render(&loaded.map, &loaded.labels));
            0
        }
        "check" => {
            let problems = check(&loaded.map, Some(&vocabulary));
            if !problems.is_empty() {
                for problem in problems {
                    eprintln!("problem: {problem}");
                }
                return 1;
            }
            println!(
                "ok: {} nodes, {} areas",
                flatten(&loaded.map).len(),
                loaded.map.areas.len()
            );
            0
        }
        "drift" => {
            let problems = drift(&loaded.map, &repo_path);
            if !problems.is_empty() {
                for problem in problems {
                    eprintln!("drift: {problem}");
                }
                return 1;
            }
            println!("ok: every pointer still resolves in {repo_path}");
            0
        }
        "flatten" => {
            let rows: Vec<Value> = flatten(&loaded.map)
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
            let rendered = serde_json::to_string_pretty(&rows).unwrap_or_else(|_| "[]".to_string());
            println!("{rendered}");
            0
        }
        _ => {
            let status_filter = flags.get("--status").map(String::as_str);
            let rows = list_rows(&loaded.map, &loaded.labels, status_filter);
            println!("{}", rows.join("\n"));
            0
        }
    }
}