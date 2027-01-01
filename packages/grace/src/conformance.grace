//! Tier1 conformance runner for the Grace package (no TS runtime involved).

use std.json.{JsonDoc, JsonBuilder}
use std.fs
use std.str
use std.sys
use std.io
use lib

fn get_array(doc: JsonDoc, key: str) -> i64 {
    let idx = doc.obj_find(0, key)
    if idx >= 0 && doc.node_kind(idx) == 5 { return idx }
    -1
}

fn string_array(doc: JsonDoc, arr_idx: i64, mut out: StrVec) -> bool {
    if arr_idx < 0 { return false }
    let end = doc.node_end(arr_idx)
    var ci = arr_idx + 1
    while ci < end {
        if doc.node_kind(ci) != 4 { return false }
        out.push(doc.node_str(ci))
        ci = doc.node_next(ci)
    }
    true
}

fn json_string_array(items: StrVec) -> str {
    var jb = JsonBuilder.new()
    jb.begin_arr()
    var i: i64 = 0
    while i < items.len() {
        jb.push_str(items.get(i))
        i += 1
    }
    jb.end_arr()
    jb.finish()
}

fn same_strings(a: StrVec, b: StrVec) -> bool {
    if a.len() != b.len() { return false }
    var i: i64 = 0
    while i < a.len() {
        if !str.eq(a.get(i), b.get(i)) { return false }
        i += 1
    }
    true
}

fn diff_strings(label: str, actual: StrVec, expected: StrVec) -> str {
    label + "\n  expected: " + json_string_array(expected) + "\n  actual:   " + json_string_array(actual)
}

fn flatten_matches(expected: JsonDoc, rows: Vec[lib.FlatRow]) -> bool {
    let fi = get_array(expected, "flatten")
    if fi < 0 { return false }
    if expected.node_len(fi) != rows.len() { return false }
    var ci = fi + 1
    let end = expected.node_end(fi)
    var idx: i64 = 0
    while ci < end {
        if expected.node_kind(ci) != 6 { return false }
        let row = rows[idx]
        let ki = expected.obj_find(ci, "key")
        let ai = expected.obj_find(ci, "area")
        let di = expected.obj_find(ci, "depth")
        let pi = expected.obj_find(ci, "parent")
        if ki < 0 || expected.node_kind(ki) != 4 || !str.eq(expected.node_str(ki), row.key) { return false }
        if ai < 0 || expected.node_kind(ai) != 4 || !str.eq(expected.node_str(ai), row.area) { return false }
        if di < 0 || expected.node_kind(di) != 2 || expected.node_i64(di) != row.depth { return false }
        if pi < 0 || expected.node_kind(pi) != 4 || !str.eq(expected.node_str(pi), row.parent) { return false }
        ci = expected.node_next(ci)
        idx += 1
    }
    true
}

fn main() -> i64 with fs.Read {
    var fixtures_dir = "../../conformance/fixtures"
    var i: i64 = 1
    while i < sys.argc() {
        let a = sys.arg(i)
        if str.eq(a, "--fixtures") {
            i += 1
            if i < sys.argc() { fixtures_dir = sys.arg(i) }
        } else if str.starts_with(a, "--fixtures=") {
            fixtures_dir = str.slice(a, 11, str.len(a))
        } else if !str.starts_with(a, "--") && str.len(fixtures_dir) > 0 && str.eq(fixtures_dir, "../../conformance/fixtures") {
            fixtures_dir = a
        }
        i += 1
    }

    let listing = fs.list_dir(fixtures_dir)
    var files = StrVec.new()
    var li: i64 = 0
    while li < listing.len() {
        let name = listing.get(li)
        if str.ends_with(name, ".json") && !str.ends_with(name, ".expected.json") {
            files.push(name)
        }
        li += 1
    }
    if files.len() == 0 {
        io.eprintln("no conformance fixtures found in " + fixtures_dir)
        return 1
    }
    files.sort()
    let empty_repo = fs.path_join(fixtures_dir, "empty.repo")

    var failed: i64 = 0
    var fi: i64 = 0
    while fi < files.len() {
        let file = files.get(fi)
        let name = str.slice(file, 0, str.len(file) - 5)
        let input_path = fs.path_join(fixtures_dir, file)
        let expected_path = fs.path_join(fixtures_dir, name + ".expected.json")
        let doc = JsonDoc.parse(fs.read_text(input_path))
        let expected = JsonDoc.parse(fs.read_text(expected_path))

        var failures = StrVec.new()
        if !doc.is_valid() {
            let parse_err: str = doc.error_msg()
            failures.push("parse: " + parse_err)
        } else if !expected.is_valid() {
            let parse_err: str = expected.error_msg()
            failures.push("parse expected: " + parse_err)
        } else {
            let rows = lib.flatten_doc(doc)
            let keys = lib.sorted_strings(unique_keys(rows))
            let problems = lib.sorted_strings(lib.check_doc(doc, lib.document_statuses(doc)))
            let candidate = fs.path_join(fixtures_dir, name + ".repo")
            let repo = if fs.is_dir(candidate) { candidate } else { empty_repo }
            let drift_problems = lib.sorted_strings(lib.drift_doc(doc, repo))

            if !flatten_matches(expected, rows) {
                let expected_json: str = expected.to_json()
                failures.push("flatten\n  expected: " + expected_json + "\n  actual:   " + lib.flatten_json(doc))
            }
            var ekeys = StrVec.new()
            if !string_array(expected, get_array(expected, "keys"), mut ekeys) || !same_strings(keys, ekeys) {
                failures.push(diff_strings("keys", keys, ekeys))
            }
            var echeck = StrVec.new()
            if !string_array(expected, get_array(expected, "check"), mut echeck) || !same_strings(problems, echeck) {
                failures.push(diff_strings("check", problems, echeck))
            }
            var edrift = StrVec.new()
            if !string_array(expected, get_array(expected, "drift"), mut edrift) || !same_strings(drift_problems, edrift) {
                failures.push(diff_strings("drift", drift_problems, edrift))
            }
            if failures.len() == 0 {
                io.println("ok " + name + " (rows=" + str.from_i64(rows.len()) + ", keys=" + str.from_i64(keys.len()) + ", check=" + str.from_i64(problems.len()) + ", drift=" + str.from_i64(drift_problems.len()) + ")")
            }
        }
        if failures.len() > 0 {
            failed += 1
            io.eprintln("FAIL " + name)
            var x: i64 = 0
            while x < failures.len() {
                io.eprintln("  " + failures.get(x))
                x += 1
            }
        }
        fi += 1
    }

    if failed > 0 {
        io.eprintln(str.from_i64(failed) + "/" + str.from_i64(files.len()) + " fixture(s) failed")
        return 1
    }
    io.println("ok: " + str.from_i64(files.len()) + " Grace Tier1 fixtures match expected (sorted problems, keys set)")
    0
}

fn unique_keys(rows: Vec[lib.FlatRow]) -> StrVec {
    var out = StrVec.new()
    var i: i64 = 0
    while i < rows.len() {
        let key = rows[i].key
        if !lib.contains_str(out, key) { out.push(key) }
        i += 1
    }
    out
}
