use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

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

fn cli(args: &[&str], cwd: &Path) -> (i32, String, String) {
    let output = Command::new(env!("CARGO_BIN_EXE_domain-ts-rust"))
        .args(args)
        .current_dir(cwd)
        .output()
        .expect("run CLI");
    (
        output.status.code().unwrap_or(-1),
        String::from_utf8_lossy(&output.stdout).into_owned(),
        String::from_utf8_lossy(&output.stderr).into_owned(),
    )
}

#[test]
fn check_valid_and_problems_fixtures() {
    let root = repo_root();
    let valid = fixtures_dir().join("valid.json").to_string_lossy().into_owned();
    let (code, stdout, stderr) = cli(&["check", "--map", &valid], &root);
    assert_eq!(code, 0, "{stderr}");
    assert_eq!(stdout, "ok: 6 nodes, 2 areas\n");
    assert_eq!(stderr, "");

    let problems = fixtures_dir().join("problems.json").to_string_lossy().into_owned();
    let (code, stdout, stderr) = cli(&["check", "--map", &problems], &root);
    assert_eq!(code, 1);
    assert_eq!(stdout, "");
    assert_eq!(
        stderr,
        "problem: duplicate key: alpha-node-sub\n\
problem: illegal status: alpha-node-sub = bogus\n\
problem: missing expect: alpha-node-sub\n\
problem: missing entry: alpha-broken\n\
problem: missing expect: alpha-broken\n\
problem: missing entry: alpha-noentry\n\
problem: dangling dependsOn: alpha-dep -> alpha-ghost\n"
    );

    let (code, _, stderr) = cli(
        &["check", "--map", &problems, "--statuses", "live,wip,bogus"],
        &root,
    );
    assert_eq!(code, 1);
    assert!(!stderr.contains("illegal status:"), "{stderr}");
    assert_eq!(
        stderr,
        "problem: duplicate key: alpha-node-sub\n\
problem: missing expect: alpha-node-sub\n\
problem: missing entry: alpha-broken\n\
problem: missing expect: alpha-broken\n\
problem: missing entry: alpha-noentry\n\
problem: dangling dependsOn: alpha-dep -> alpha-ghost\n"
    );
}

#[test]
fn drift_valid_and_missing_fixtures() {
    let root = repo_root();
    let valid = fixtures_dir().join("valid.json").to_string_lossy().into_owned();
    let valid_repo = fixtures_dir().join("valid.repo").to_string_lossy().into_owned();
    let (code, stdout, stderr) = cli(&["drift", "--map", &valid, "--repo", &valid_repo], &root);
    assert_eq!(code, 0, "{stderr}");
    assert_eq!(stdout, format!("ok: every pointer still resolves in {valid_repo}\n"));

    let drift_map = fixtures_dir().join("drift.json").to_string_lossy().into_owned();
    let drift_repo = fixtures_dir().join("drift.repo").to_string_lossy().into_owned();
    let (code, _, stderr) = cli(&["drift", "--map", &drift_map, "--repo", &drift_repo], &root);
    assert_eq!(code, 1);
    assert_eq!(
        stderr,
        "drift: missing entry file: gateway-missing -> src/gone.ts\n\
drift: missing entry file: gateway-missing-symbol -> src/gone-symbol.ts\n\
drift: missing entry file: gateway-parent-child -> src/child-gone.ts\n"
    );
}

#[test]
fn render_list_and_flatten_outputs() {
    let root = repo_root();
    let sample = manifest_dir().join("examples").join("sample.json");
    let sample_arg = sample.to_string_lossy().into_owned();
    let golden = manifest_dir().join("tests").join("golden");

    let (code, stdout, stderr) = cli(&["render", "--map", &sample_arg], &root);
    assert_eq!(code, 0, "{stderr}");
    assert_eq!(stdout, fs::read_to_string(golden.join("sample.render.txt")).unwrap());

    let (code, stdout, stderr) = cli(&["list", "--map", &sample_arg], &root);
    assert_eq!(code, 0, "{stderr}");
    assert_eq!(stdout, fs::read_to_string(golden.join("sample.list.txt")).unwrap());

    let (code, stdout, _) = cli(
        &["list", "--map", &sample_arg, "--status", "wip"],
        &root,
    );
    assert_eq!(code, 0);
    assert_eq!(
        stdout,
        "storefront-catalog-sort [\u{8fdb}\u{884c}\u{4e2d}] \u{2014} orders the grid by price per kg or arrival date\n"
    );

    let order = fixtures_dir().join("order.json").to_string_lossy().into_owned();
    let (code, stdout, _) = cli(&["flatten", "--map", &order], &root);
    assert_eq!(code, 0);
    let rows: serde_json::Value = serde_json::from_str(&stdout).unwrap();
    let summary: Vec<(String, u64, String)> = rows
        .as_array()
        .unwrap()
        .iter()
        .map(|row| {
            (
                row["key"].as_str().unwrap().to_string(),
                row["depth"].as_u64().unwrap(),
                row["parent"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    assert_eq!(
        summary,
        vec![
            ("zeta-second".to_string(), 1, "zeta".to_string()),
            ("zeta-first".to_string(), 1, "zeta".to_string()),
            ("zeta-first-b".to_string(), 2, "zeta-first".to_string()),
            ("zeta-first-b-deep".to_string(), 3, "zeta-first-b".to_string()),
            ("zeta-first-a".to_string(), 2, "zeta-first".to_string()),
            ("alpha-only".to_string(), 1, "alpha".to_string()),
        ]
    );
}

#[test]
fn missing_and_invalid_maps_fail_cleanly() {
    let root = repo_root();
    let missing = repo_root().join("does-not-exist.json").to_string_lossy().into_owned();
    let (code, _, stderr) = cli(&["check", "--map", &missing], &root);
    assert_eq!(code, 1);
    assert!(stderr.contains("map not found:"), "{stderr}");

    let tmp = std::env::temp_dir().join(format!("domain-ts-rust-bad-{}.json", std::process::id()));
    fs::write(&tmp, "{\"version\": 2, \"map\": {}}").unwrap();
    let (code, _, stderr) = cli(&["check", "--map", &tmp.to_string_lossy()], &root);
    let _ = fs::remove_file(&tmp);
    assert_eq!(code, 1);
    assert!(stderr.contains("invalid canonical map:"), "{stderr}");
    assert!(stderr.contains("unsupported version 2"), "{stderr}");
}