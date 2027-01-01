//! domain-ts-grace CLI over canonical JSON documents.

use std.json.{JsonDoc}
use std.fs
use std.str
use std.sys
use std.io
use lib

const USAGE: str = "domain-ts-grace — feature map over canonical JSON\n" +
    "\n" +
    "usage: domain-ts-grace <command> [--map map.json] [--repo .]\n" +
    "\n" +
    "commands:\n" +
    "  flatten             print the flattened rows as JSON\n" +
    "  check               structure gate: status, entry, expect, dangling dependsOn\n" +
    "  drift               pointer gate: every entry file exists\n" +
    "  render              print the generated markdown view (every field)\n" +
    "  list                every key: key [status] — does (--status <s> filters)\n" +
    "\n" +
    "options:\n" +
    "  --map <path>        canonical JSON map document (default docs/features/map.json)\n" +
    "  --repo <path>       repo root for drift (default .)\n" +
    "  --statuses <a,b>    status vocabulary override for check\n" +
    "  --status <s>        filter list output by status\n" +
    "  --version, -v       print the package version\n" +
    "  --help, -h          print this help\n"

fn split_statuses(raw: str) -> StrVec {
    let parts = str.split(raw, ",")
    var out = StrVec.new()
    var i: i64 = 0
    while i < parts.len() {
        out.push(str.trim(parts.get(i)))
        i += 1
    }
    out
}

fn is_subcommand(sub: str) -> bool {
    str.eq(sub, "render") || str.eq(sub, "check") || str.eq(sub, "drift") || str.eq(sub, "flatten") || str.eq(sub, "list")
}

fn main() -> i64 with fs.Read {
    var map_path = "docs/features/map.json"
    var repo_path = "."
    var statuses_flag = ""
    var has_statuses_flag = false
    var status_filter = ""
    var help = false
    var version_flag = false
    var positional = StrVec.new()

    var i: i64 = 1
    while i < sys.argc() {
        let a = sys.arg(i)
        if str.eq(a, "--help") || str.eq(a, "-h") || str.eq(a, "help") {
            help = true
        } else if str.eq(a, "--version") || str.eq(a, "-v") {
            version_flag = true
        } else if str.eq(a, "--map") {
            i += 1
            if i < sys.argc() { map_path = sys.arg(i) }
        } else if str.starts_with(a, "--map=") {
            map_path = str.slice(a, 6, str.len(a))
        } else if str.eq(a, "--repo") {
            i += 1
            if i < sys.argc() { repo_path = sys.arg(i) }
        } else if str.starts_with(a, "--repo=") {
            repo_path = str.slice(a, 7, str.len(a))
        } else if str.eq(a, "--statuses") {
            i += 1
            if i < sys.argc() {
                statuses_flag = sys.arg(i)
                has_statuses_flag = true
            }
        } else if str.starts_with(a, "--statuses=") {
            statuses_flag = str.slice(a, 11, str.len(a))
            has_statuses_flag = true
        } else if str.eq(a, "--status") {
            i += 1
            if i < sys.argc() { status_filter = sys.arg(i) }
        } else if str.starts_with(a, "--status=") {
            status_filter = str.slice(a, 9, str.len(a))
        } else if str.starts_with(a, "--") {
            // ignore unknown boolean flags
        } else {
            positional.push(a)
        }
        i += 1
    }

    if help {
        io.print(USAGE)
        return 0
    }
    if version_flag {
        io.println(lib.version())
        return 0
    }

    var sub = "render"
    if positional.len() > 0 { sub = positional.get(0) }
    if !is_subcommand(sub) {
        io.eprintln("unknown subcommand: " + sub + " (render | check | drift | flatten | list)")
        return 1
    }

    if !fs.exists(map_path) {
        io.eprintln("map not found: " + map_path)
        io.eprintln("pass --map <path> to the canonical JSON map")
        return 1
    }

    let text = fs.read_text(map_path)
    let doc = JsonDoc.parse(text)
    if !doc.is_valid() {
        let err_text: str = doc.error_msg()
        io.eprintln("invalid canonical map: " + map_path + ": " + err_text)
        return 1
    }
    let shape_error = lib.validate_document(doc)
    if str.len(shape_error) > 0 {
        io.eprintln("invalid canonical map: " + map_path + ": " + shape_error)
        return 1
    }

    var vocabulary = lib.document_statuses(doc)
    if has_statuses_flag && str.len(statuses_flag) > 0 {
        vocabulary = split_statuses(statuses_flag)
    }

    if str.eq(sub, "render") {
        io.println(lib.render_doc(doc))
        return 0
    }
    if str.eq(sub, "check") {
        let problems = lib.check_doc(doc, vocabulary)
        if problems.len() > 0 {
            var pi: i64 = 0
            while pi < problems.len() {
                io.eprintln("problem: " + problems.get(pi))
                pi += 1
            }
            return 1
        }
        let rows = lib.flatten_doc(doc)
        io.println("ok: " + str.from_i64(rows.len()) + " nodes, " + str.from_i64(lib.area_count(doc)) + " areas")
        return 0
    }
    if str.eq(sub, "drift") {
        let problems = lib.drift_doc(doc, repo_path)
        if problems.len() > 0 {
            var pi: i64 = 0
            while pi < problems.len() {
                io.eprintln("drift: " + problems.get(pi))
                pi += 1
            }
            return 1
        }
        io.println("ok: every pointer still resolves in " + repo_path)
        return 0
    }
    if str.eq(sub, "flatten") {
        io.print(lib.flatten_json(doc))
        return 0
    }
    if str.eq(sub, "list") {
        let lines = lib.list_lines(doc, status_filter)
        io.println(lines.join("\n"))
        return 0
    }
    1
}
