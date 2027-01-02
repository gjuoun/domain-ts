//! domain-ts-grace — canonical feature-map JSON model, Tier1 gates and views.
//!
//! Reads canonical JSON with `std.json.JsonDoc` (declaration order preserved by
//! walking the flat tape), provides the native canonical builder, and the
//! flatten/check/drift/render/list operations over the contract in spec/README.md.

use std.json
use std.json.{JsonDoc, JsonBuilder}
use std.str
use std.fs
use std.sys
use std.io

/// package.grace embedded at compile time; the CLI version comes from it.
pub const MANIFEST: str = include_str("../package.grace")

pub fn version() -> str {
    let marker = "version:"
    let at = str.find(MANIFEST, marker)
    if at < 0 { return "0.4.1" }
    let rest = str.slice(MANIFEST, at + str.len(marker), str.len(MANIFEST))
    let q0 = str.find(rest, "\"")
    if q0 < 0 { return "0.4.1" }
    let tail = str.slice(rest, q0 + 1, str.len(rest))
    let q1 = str.find(tail, "\"")
    if q1 < 0 { return "0.4.1" }
    str.slice(tail, 0, q1)
}

fn dup(s: str) -> str {
    str.slice(s, 0, str.len(s))
}

const K_NULL: i64 = 0
const K_BOOL: i64 = 1
const K_INT: i64 = 2
const K_FLOAT: i64 = 3
const K_STR: i64 = 4
const K_ARRAY: i64 = 5
const K_OBJ: i64 = 6

/// One flattened node row in depth-first declaration (pre-order) order.
pub struct FlatRow {
    pub key: str,
    pub area: str,
    pub depth: i64,
    pub parent: str,
    pub idx: i64,
}

// ---------------------------------------------------------------------------
// Small string-vector helpers
// ---------------------------------------------------------------------------

pub fn contains_str(items: StrVec, needle: str) -> bool {
    var i: i64 = 0
    while i < items.len() {
        if str.eq(items.get(i), needle) { return true }
        i += 1
    }
    false
}

pub fn copy_strings(items: StrVec) -> StrVec {
    var out = StrVec.new()
    var i: i64 = 0
    while i < items.len() {
        out.push(dup(items.get(i)))
        i += 1
    }
    out
}

pub fn sorted_strings(items: StrVec) -> StrVec {
    var out = copy_strings(items)
    out.sort()
    out
}

fn push_unique(mut items: StrVec, value: str) {
    if !contains_str(items, value) { items.push(dup(value)) }
}

/// Byte length of a JS `\s` whitespace code point at byte index `i`, or 0.
fn ws_len_at(s: str, i: i64, n: i64) -> i64 {
    let b = str.byte_at(s, i)
    if b == 32 || (b >= 9 && b <= 13) { return 1 }
    let b1 = if i + 1 < n { str.byte_at(s, i + 1) } else { -1 }
    if b == 0xC2 && b1 == 0xA0 { return 2 }
    if i + 2 >= n { return 0 }
    let b2 = str.byte_at(s, i + 2)
    if b == 0xE1 && b1 == 0x9A && b2 == 0x80 { return 3 }
    if b == 0xE2 {
        if b1 == 0x80 && ((b2 >= 0x80 && b2 <= 0x8A) || b2 == 0xA8 || b2 == 0xA9 || b2 == 0xAF) {
            return 3
        }
        if b1 == 0x81 && b2 == 0x9F { return 3 }
    }
    if b == 0xE3 && b1 == 0x80 && b2 == 0x80 { return 3 }
    if b == 0xEF && b1 == 0xBB && b2 == 0xBF { return 3 }
    0
}

/// Collapse runs of whitespace to one space and trim the ends (JS \s).
fn collapse_ws(s: str) -> str {
    var sb = StringBuilder.new()
    let n = str.len(s)
    var i: i64 = 0
    var pending = false
    var started = false
    while i < n {
        let w = ws_len_at(s, i, n)
        if w > 0 {
            if started { pending = true }
            i += w
        } else {
            if pending {
                sb.push_byte(32)
                pending = false
            }
            sb.push_byte(str.byte_at(s, i))
            started = true
            i += 1
        }
    }
    sb.finish()
}

fn utf8_count(s: str) -> i64 {
    var n: i64 = 0
    let len = str.len(s)
    var i: i64 = 0
    while i < len {
        let b = str.byte_at(s, i)
        if (b & 0xC0) != 0x80 { n += 1 }
        i += 1
    }
    n
}

fn utf8_prefix(s: str, want: i64) -> str {
    if want <= 0 { return "" }
    var n: i64 = 0
    let len = str.len(s)
    var i: i64 = 0
    while i < len {
        let b = str.byte_at(s, i)
        if (b & 0xC0) != 0x80 {
            if n == want { return str.slice(s, 0, i) }
            n += 1
        }
        i += 1
    }
    dup(s)
}

fn one_line(s: str, max_chars: i64) -> str {
    let flat = collapse_ws(s)
    if utf8_count(flat) > max_chars {
        return utf8_prefix(flat, max_chars - 1) + "…"
    }
    flat
}

// ---------------------------------------------------------------------------
// JsonDoc tape helpers
// ---------------------------------------------------------------------------

fn kind(doc: JsonDoc, idx: i64) -> i64 {
    if idx < 0 { return -1 }
    doc.node_kind(idx)
}

/// JS `String(value)` for status/problem text.
pub fn js_string(doc: JsonDoc, idx: i64) -> str {
    let k = kind(doc, idx)
    if k == K_NULL { return "null" }
    if k == K_BOOL {
        if doc.node_bool(idx) { return "true" }
        return "false"
    }
    if k == K_INT { return str.from_i64(doc.node_i64(idx)) }
    if k == K_FLOAT { return js_float_text(doc.node_f64(idx)) }
    if k == K_STR { return doc.node_str(idx) }
    if k == K_ARRAY {
        var sb = StringBuilder.new()
        let end = doc.node_end(idx)
        var ci = idx + 1
        var first = true
        while ci < end {
            if !first { sb.push_str(",") }
            let item_kind = kind(doc, ci)
            if item_kind != K_NULL {
                sb.push_str(js_string(doc, ci))
            }
            first = false
            ci = doc.node_next(ci)
        }
        return sb.finish()
    }
    if k == K_OBJ { return "[object Object]" }
    "undefined"
}

/// JS `String(number)`: compact digits reformatted with JS fixed/exponent thresholds.
fn js_float_text(v: f64) -> str {
    if v != v { return "NaN" }
    if v == 0.0 { return "0" }
    var negative = false
    var a = v
    if a < 0.0 {
        negative = true
        a = 0.0 - a
    }
    let raw = str.from_f64(a, -1)
    let epos = str.find(raw, "e")
    var mant = raw
    var exp_part: i64 = 0
    if epos >= 0 {
        mant = str.slice(raw, 0, epos)
        let exp_text = str.slice(raw, epos + 1, str.len(raw))
        var et = exp_text
        var exp_neg = false
        if str.starts_with(et, "-") {
            exp_neg = true
            et = str.slice(et, 1, str.len(et))
        } else if str.starts_with(et, "+") {
            et = str.slice(et, 1, str.len(et))
        }
        var ei: i64 = 0
        while ei < str.len(et) {
            let c = str.byte_at(et, ei)
            if c >= 48 && c <= 57 { exp_part = exp_part * 10 + (c - 48) }
            ei += 1
        }
        if exp_neg { exp_part = 0 - exp_part }
    }
    let dot = str.find(mant, ".")
    var digits = mant
    var p: i64 = str.len(mant) + exp_part
    if dot >= 0 {
        let int_part = str.slice(mant, 0, dot)
        let frac_part = str.slice(mant, dot + 1, str.len(mant))
        digits = int_part + frac_part
        p = str.len(int_part) + exp_part
    }
    var start: i64 = 0
    let dlen = str.len(digits)
    while start < dlen && str.byte_at(digits, start) == 48 { start += 1 }
    if start >= dlen { return "0" }
    digits = str.slice(digits, start, dlen)
    p = p - start
    var end = str.len(digits)
    while end > 1 && str.byte_at(digits, end - 1) == 48 { end -= 1 }
    digits = str.slice(digits, 0, end)
    let k = str.len(digits)
    let n = p
    var body = ""
    if k <= n && n <= 21 {
        var sb = StringBuilder.new()
        sb.push_str(digits)
        var z = n - k
        while z > 0 { sb.push_byte(48); z -= 1 }
        body = sb.finish()
    } else if 0 < n && n <= 21 {
        body = str.slice(digits, 0, n) + "." + str.slice(digits, n, k)
    } else if -6 < n && n <= 0 {
        var sb = StringBuilder.new()
        sb.push_str("0.")
        var z = 0 - n
        while z > 0 { sb.push_byte(48); z -= 1 }
        sb.push_str(digits)
        body = sb.finish()
    } else {
        let exp = n - 1
        var mant_text = digits
        if k > 1 { mant_text = str.slice(digits, 0, 1) + "." + str.slice(digits, 1, k) }
        var exp_sign = "+"
        var abs_exp = exp
        if exp < 0 {
            exp_sign = "-"
            abs_exp = 0 - exp
        }
        body = mant_text + "e" + exp_sign + str.from_i64(abs_exp)
    }
    if negative { return "-" + body }
    body
}

pub fn is_truthy(doc: JsonDoc, idx: i64) -> bool {
    let k = kind(doc, idx)
    if k == K_NULL || k < 0 { return false }
    if k == K_BOOL { return doc.node_bool(idx) }
    if k == K_INT { return doc.node_i64(idx) != 0 }
    if k == K_FLOAT { return doc.node_f64(idx) != 0.0 }
    if k == K_STR { return str.len(doc.node_str(idx)) > 0 }
    true
}

fn is_empty_entry(doc: JsonDoc, idx: i64) -> bool {
    let k = kind(doc, idx)
    if k == K_NULL || k < 0 { return true }
    if k == K_STR { return str.len(doc.node_str(idx)) == 0 }
    if k == K_ARRAY { return doc.node_len(idx) == 0 }
    false
}

fn status_text(doc: JsonDoc, node_idx: i64) -> str {
    let si = doc.obj_find(node_idx, "status")
    if si < 0 { return "undefined" }
    js_string(doc, si)
}

fn render_status(doc: JsonDoc, node_idx: i64) -> str {
    let si = doc.obj_find(node_idx, "status")
    if si < 0 { return "" }
    if kind(doc, si) == K_NULL { return "" }
    js_string(doc, si)
}

fn label_or(doc: JsonDoc, status_value: str) -> str {
    let li = doc.obj_find(0, "labels")
    if li >= 0 && kind(doc, li) == K_OBJ {
        let vi = doc.obj_find(li, status_value)
        if vi >= 0 && kind(doc, vi) == K_STR { return doc.node_str(vi) }
    }
    dup(status_value)
}

fn entry_file(doc: JsonDoc, node_idx: i64) -> str {
    let ei = doc.obj_find(node_idx, "entry")
    if ei < 0 { return "" }
    let k = kind(doc, ei)
    if k == K_STR { return doc.node_str(ei) }
    if k == K_OBJ {
        let fi = doc.obj_find(ei, "file")
        if fi >= 0 && kind(doc, fi) == K_STR { return doc.node_str(fi) }
    }
    ""
}

fn pointer_text(doc: JsonDoc, idx: i64) -> str {
    if idx < 0 { return "" }
    let k = kind(doc, idx)
    if k == K_STR { return doc.node_str(idx) }
    if k != K_OBJ { return "" }
    let fi = doc.obj_find(idx, "file")
    if fi >= 0 {
        let sym_idx = doc.obj_find(idx, "symbol")
        if sym_idx >= 0 && is_truthy(doc, sym_idx) {
            return js_string(doc, fi) + "#" + js_string(doc, sym_idx)
        }
        if kind(doc, fi) == K_STR { return doc.node_str(fi) }
        return ""
    }
    let mi = doc.obj_find(idx, "method")
    let pi = doc.obj_find(idx, "path")
    if mi >= 0 && is_truthy(doc, mi) {
        let path_text = if pi >= 0 { js_string(doc, pi) } else { "" }
        return js_string(doc, mi) + " " + path_text
    }
    if pi >= 0 {
        if kind(doc, pi) == K_STR { return doc.node_str(pi) }
        return js_string(doc, pi)
    }
    ""
}

// ---------------------------------------------------------------------------
// Validation
// ---------------------------------------------------------------------------

fn validate_nodes(doc: JsonDoc, nodes_idx: i64, where_text: str) -> str {
    if kind(doc, nodes_idx) != K_OBJ { return "canonical map: " + where_text + " must be an object" }
    let end = doc.node_end(nodes_idx)
    var i = nodes_idx + 1
    while i < end {
        let segment = doc.node_str(i)
        let node_idx = doc.node_next(i)
        let here = where_text + "." + segment
        if kind(doc, node_idx) != K_OBJ { return "canonical map: " + here + " must be an object" }
        let ci = doc.obj_find(node_idx, "children")
        if ci >= 0 {
            let child_err = validate_nodes(doc, ci, here + ".children")
            if str.len(child_err) > 0 { return child_err }
        }
        i = doc.node_next(node_idx)
    }
    ""
}

/// Returns an empty string when the document matches the canonical shape.
pub fn validate_document(doc: JsonDoc) -> str {
    if !doc.is_valid() { return "canonical map: invalid JSON" }
    if doc.root_kind() != K_OBJ { return "canonical map: document must be an object" }
    if !doc.has_key("version") { return "canonical map: unsupported version undefined" }
    let vi = doc.obj_find(0, "version")
    var version_ok = false
    if kind(doc, vi) == K_INT && doc.node_i64(vi) == 1 { version_ok = true }
    if kind(doc, vi) == K_FLOAT && doc.node_f64(vi) == 1.0 { version_ok = true }
    if !version_ok { return "canonical map: unsupported version " + js_string(doc, vi) }
    let mi = doc.obj_find(0, "map")
    if mi < 0 || kind(doc, mi) != K_OBJ { return "canonical map: map must be an object" }
    let end = doc.node_end(mi)
    var i = mi + 1
    while i < end {
        let area_key = doc.node_str(i)
        let area_idx = doc.node_next(i)
        if kind(doc, area_idx) != K_OBJ { return "canonical map: area " + area_key + " must be an object" }
        let ni = doc.obj_find(area_idx, "nodes")
        if ni < 0 { return "canonical map: map." + area_key + ".nodes must be an object" }
        let node_err = validate_nodes(doc, ni, "map." + area_key + ".nodes")
        if str.len(node_err) > 0 { return node_err }
        i = doc.node_next(area_idx)
    }
    let li = doc.obj_find(0, "labels")
    if li >= 0 && kind(doc, li) != K_OBJ { return "canonical map: labels must be an object" }
    let si = doc.obj_find(0, "statuses")
    if si >= 0 {
        if kind(doc, si) != K_ARRAY { return "canonical map: statuses must be an array of strings" }
        let send = doc.node_end(si)
        var ci = si + 1
        while ci < send {
            if kind(doc, ci) != K_STR { return "canonical map: statuses must be an array of strings" }
            ci = doc.node_next(ci)
        }
    }
    ""
}

// ---------------------------------------------------------------------------
// Flatten
// ---------------------------------------------------------------------------

fn walk_nodes(doc: JsonDoc, nodes_idx: i64, area_key: str, prefix: str, depth: i64, parent: str, mut out: Vec[FlatRow]) {
    let end = doc.node_end(nodes_idx)
    var i = nodes_idx + 1
    while i < end {
        let segment = doc.node_str(i)
        let node_idx = doc.node_next(i)
        if kind(doc, node_idx) == K_OBJ {
            let key = prefix + "-" + segment
            out.push(FlatRow { key: dup(key), area: dup(area_key), depth: depth, parent: dup(parent), idx: node_idx })
            let ci = doc.obj_find(node_idx, "children")
            if ci >= 0 && kind(doc, ci) == K_OBJ {
                walk_nodes(doc, ci, area_key, key, depth + 1, key, mut out)
            }
        }
        i = doc.node_next(node_idx)
    }
}

pub fn flatten_doc(doc: JsonDoc) -> Vec[FlatRow] {
    var out = Vec[FlatRow].new()
    if !doc.is_valid() || doc.root_kind() != K_OBJ { return out }
    let mi = doc.obj_find(0, "map")
    if mi < 0 || kind(doc, mi) != K_OBJ { return out }
    let end = doc.node_end(mi)
    var i = mi + 1
    while i < end {
        let area_key = doc.node_str(i)
        let area_idx = doc.node_next(i)
        if kind(doc, area_idx) == K_OBJ {
            let ni = doc.obj_find(area_idx, "nodes")
            if ni >= 0 && kind(doc, ni) == K_OBJ {
                walk_nodes(doc, ni, area_key, area_key, 1, area_key, mut out)
            }
        }
        i = doc.node_next(area_idx)
    }
    out
}

pub fn area_count(doc: JsonDoc) -> i64 {
    let mi = doc.obj_find(0, "map")
    if mi < 0 || kind(doc, mi) != K_OBJ { return 0 }
    doc.node_len(mi)
}

pub fn area_name(doc: JsonDoc, area_key: str) -> str {
    let mi = doc.obj_find(0, "map")
    if mi < 0 || kind(doc, mi) != K_OBJ { return dup(area_key) }
    let ai = doc.obj_find(mi, area_key)
    if ai < 0 || kind(doc, ai) != K_OBJ { return dup(area_key) }
    let ni = doc.obj_find(ai, "name")
    if ni >= 0 && kind(doc, ni) == K_STR { return doc.node_str(ni) }
    dup(area_key)
}

// ---------------------------------------------------------------------------
// Status vocabulary
// ---------------------------------------------------------------------------

pub fn document_statuses(doc: JsonDoc) -> StrVec {
    var out = StrVec.new()
    let si = doc.obj_find(0, "statuses")
    if si >= 0 && kind(doc, si) == K_ARRAY {
        let end = doc.node_end(si)
        var ci = si + 1
        while ci < end {
            if kind(doc, ci) == K_STR { out.push(doc.node_str(ci)) }
            ci = doc.node_next(ci)
        }
        return out
    }
    let rows = flatten_doc(doc)
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        let sti = doc.obj_find(row.idx, "status")
        if sti >= 0 && kind(doc, sti) == K_STR {
            push_unique(mut out, doc.node_str(sti))
        }
        i += 1
    }
    out
}

// ---------------------------------------------------------------------------
// Tier1 check & drift
// ---------------------------------------------------------------------------

pub fn check_doc(doc: JsonDoc, statuses: StrVec) -> StrVec {
    let rows = flatten_doc(doc)
    var problems = StrVec.new()
    var keys = StrVec.new()
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        if contains_str(keys, row.key) {
            problems.push("duplicate key: " + row.key)
        }
        keys.push(row.key)

        let sti = doc.obj_find(row.idx, "status")
        var status_ok = false
        if sti >= 0 && kind(doc, sti) == K_STR {
            if contains_str(statuses, doc.node_str(sti)) { status_ok = true }
        }
        if !status_ok {
            problems.push("illegal status: " + row.key + " = " + status_text(doc, row.idx))
        }

        let ei = doc.obj_find(row.idx, "entry")
        if ei < 0 || is_empty_entry(doc, ei) {
            problems.push("missing entry: " + row.key)
        }

        let xi = doc.obj_find(row.idx, "expect")
        if xi < 0 || !is_truthy(doc, xi) {
            problems.push("missing expect: " + row.key)
        }
        i += 1
    }
    if rows.len() == 0 {
        problems.push("empty map: no nodes")
    }
    i = 0
    while i < rows.len() {
        let row = rows[i]
        let di = doc.obj_find(row.idx, "dependsOn")
        if di >= 0 {
            let dk = kind(doc, di)
            if dk == K_ARRAY {
                let end = doc.node_end(di)
                var ci = di + 1
                while ci < end {
                    let dep = js_string(doc, ci)
                    if !contains_str(keys, dep) {
                        problems.push("dangling dependsOn: " + row.key + " -> " + dep)
                    }
                    ci = doc.node_next(ci)
                }
            } else if dk == K_STR {
                let text = doc.node_str(di)
                let text_len = str.len(text)
                var bi: i64 = 0
                while bi < text_len {
                    let lead = str.byte_at(text, bi)
                    var step: i64 = 1
                    if lead >= 0xF0 { step = 4 } else if lead >= 0xE0 { step = 3 } else if lead >= 0xC0 { step = 2 }
                    if bi + step > text_len { step = text_len - bi }
                    let dep = str.slice(text, bi, bi + step)
                    if !contains_str(keys, dep) {
                        problems.push("dangling dependsOn: " + row.key + " -> " + dep)
                    }
                    bi += step
                }
            } else if dk != K_NULL {
                problems.push("dangling dependsOn: " + row.key + " -> " + js_string(doc, di))
            }
        }
        i += 1
    }
    problems
}

fn expand_tilde(repo: str) -> str {
    if str.eq(repo, "~") { return sys.home_dir() }
    if str.starts_with(repo, "~/") {
        let rest = str.slice(repo, 2, str.len(repo))
        return fs.path_join(sys.home_dir(), rest)
    }
    dup(repo)
}

pub fn drift_doc(doc: JsonDoc, repo: str) -> StrVec with fs.Read {
    let root = expand_tilde(repo)
    let rows = flatten_doc(doc)
    var problems = StrVec.new()
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        let file = entry_file(doc, row.idx)
        if str.len(file) > 0 {
            let full = fs.path_join(root, file)
            if !fs.exists(full) {
                problems.push("missing entry file: " + row.key + " -> " + file)
            }
        }
        i += 1
    }
    problems
}

// ---------------------------------------------------------------------------
// Render & list views
// ---------------------------------------------------------------------------

fn inline_value(doc: JsonDoc, idx: i64) -> str {
    let k = kind(doc, idx)
    if k == K_NULL || k < 0 { return "null" }
    if k == K_STR { return doc.node_str(idx) }
    if k == K_BOOL { return if doc.node_bool(idx) { "true" } else { "false" } }
    if k == K_INT { return str.from_i64(doc.node_i64(idx)) }
    if k == K_FLOAT { return js_float_text(doc.node_f64(idx)) }
    if k == K_ARRAY {
        var sb = StringBuilder.new()
        let end = doc.node_end(idx)
        var ci = idx + 1
        var first = true
        while ci < end {
            if !first { sb.push_str(" · ") }
            sb.push_str(inline_value(doc, ci))
            first = false
            ci = doc.node_next(ci)
        }
        return sb.finish()
    }
    if k == K_OBJ {
        var sb = StringBuilder.new()
        let end = doc.node_end(idx)
        var ci = idx + 1
        var first = true
        while ci < end {
            let name = doc.node_str(ci)
            let vi = doc.node_next(ci)
            if !first { sb.push_str(" · ") }
            sb.push_str(name)
            sb.push_str(": ")
            sb.push_str(inline_value(doc, vi))
            first = false
            ci = doc.node_next(vi)
        }
        return sb.finish()
    }
    ""
}

fn array_has_object(doc: JsonDoc, idx: i64) -> bool {
    if kind(doc, idx) != K_ARRAY { return false }
    let end = doc.node_end(idx)
    var ci = idx + 1
    while ci < end {
        let k = kind(doc, ci)
        if k == K_OBJ || k == K_ARRAY { return true }
        ci = doc.node_next(ci)
    }
    false
}

fn render_field_lines(doc: JsonDoc, name: str, idx: i64, indent: str, mut lines: StrVec) {
    let pad = indent + "  "
    if array_has_object(doc, idx) {
        lines.push(pad + "- " + name + ":")
        let end = doc.node_end(idx)
        var ci = idx + 1
        while ci < end {
            lines.push(pad + "  - " + inline_value(doc, ci))
            ci = doc.node_next(ci)
        }
        return
    }
    let text = inline_value(doc, idx)
    let parts = str.split(text, "\n")
    let first = if parts.len() > 0 { parts.get(0) } else { "" }
    lines.push(pad + "- " + name + ": " + first)
    var j: i64 = 1
    while j < parts.len() {
        lines.push(pad + "  " + parts.get(j))
        j += 1
    }
}

fn render_node_lines(doc: JsonDoc, row: FlatRow, indent: str, mut lines: StrVec) {
    let status_value = render_status(doc, row.idx)
    let label = label_or(doc, status_value)
    lines.push(indent + "- `" + row.key + "` [" + label + "]")
    let end = doc.node_end(row.idx)
    var ci = row.idx + 1
    while ci < end {
        let name = doc.node_str(ci)
        let vi = doc.node_next(ci)
        if !str.eq(name, "status") && !str.eq(name, "children") {
            if str.eq(name, "entry") {
                let pointer = pointer_text(doc, vi)
                if str.len(pointer) > 0 {
                    lines.push(indent + "  - entry: " + pointer)
                }
            } else {
                render_field_lines(doc, name, vi, indent, mut lines)
            }
        }
        ci = doc.node_next(vi)
    }
}

pub fn render_doc(doc: JsonDoc) -> str {
    var lines = StrVec.new()
    lines.push("# feature map (generated — do not edit)")
    lines.push("")
    let rows = flatten_doc(doc)
    var current_area = ""
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        if !str.eq(row.area, current_area) {
            current_area = row.area
            let name = area_name(doc, current_area)
            if lines.len() > 0 && str.len(lines.get(lines.len() - 1)) != 0 {
                lines.push("")
            }
            if str.len(name) > 0 && !str.eq(name, current_area) {
                lines.push("## " + current_area + " — " + name)
            } else {
                lines.push("## " + current_area)
            }
            lines.push("")
        }
        var indent = ""
        var d: i64 = 1
        while d < row.depth {
            indent = indent + "  "
            d += 1
        }
        render_node_lines(doc, row, indent, mut lines)
        i += 1
    }
    lines.join("\n")
}

pub fn summary_line(doc: JsonDoc, row: FlatRow) -> str {
    let status_value = render_status(doc, row.idx)
    let label = label_or(doc, status_value)
    var text = ""
    let di = doc.obj_find(row.idx, "does")
    let xi = doc.obj_find(row.idx, "expect")
    if di >= 0 && kind(doc, di) == K_STR {
        text = doc.node_str(di)
    } else if xi >= 0 && kind(doc, xi) == K_STR {
        text = doc.node_str(xi)
    }
    var line = row.key + " [" + label + "]"
    if str.len(text) > 0 {
        line = line + " — " + one_line(text, 120)
    }
    line
}

pub fn list_lines(doc: JsonDoc, status_filter: str) -> StrVec {
    var out = StrVec.new()
    let rows = flatten_doc(doc)
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        var include = true
        if str.len(status_filter) > 0 {
            let sti = doc.obj_find(row.idx, "status")
            include = false
            if sti >= 0 && kind(doc, sti) == K_STR && str.eq(doc.node_str(sti), status_filter) {
                include = true
            }
        }
        if include { out.push(summary_line(doc, row)) }
        i += 1
    }
    out
}

pub fn flatten_json(doc: JsonDoc) -> str {
    var jb = JsonBuilder.new()
    jb.begin_arr()
    let rows = flatten_doc(doc)
    var i: i64 = 0
    while i < rows.len() {
        let row = rows[i]
        jb.begin_obj()
        jb.kv_str("key", row.key)
        jb.kv_str("area", row.area)
        jb.kv_i64("depth", row.depth)
        jb.kv_str("parent", row.parent)
        jb.end_obj()
        i += 1
    }
    jb.end_arr()
    let compact = jb.finish()
    let parsed = JsonDoc.parse(compact)
    let pretty: str = parsed.to_pretty(2)
    pretty + "\n"
}

// ---------------------------------------------------------------------------
// Native canonical builder (declaration order preserved)
// ---------------------------------------------------------------------------

struct BuilderField {
    name: str,
    is_raw: bool,
    value: str,
}

struct BuilderNode {
    segment: str,
    fields: Vec[BuilderField],
    children: Vec[i64],
}

struct BuilderArea {
    key: str,
    name: str,
    nodes: Vec[i64],
}

struct BuilderLabel {
    status: str,
    text: str,
}

/// Builds a canonical map document natively in declaration order.
pub struct Builder {
    areas: Vec[BuilderArea],
    nodes: Vec[BuilderNode],
    labels: Vec[BuilderLabel],
    statuses: StrVec,
    has_statuses: bool,
    stack: Vec[i64],
    cur_area: i64,
}

fn raw_string_array(items: StrVec) -> str {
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

fn raw_entry_symbol(file: str, symbol: str) -> str {
    var jb = JsonBuilder.new()
    jb.begin_obj()
    jb.kv_str("file", file)
    if str.len(symbol) > 0 { jb.kv_str("symbol", symbol) }
    jb.end_obj()
    jb.finish()
}

impl Builder {
    pub fn new() -> Builder {
        Builder {
            areas: Vec[BuilderArea].new(),
            nodes: Vec[BuilderNode].new(),
            labels: Vec[BuilderLabel].new(),
            statuses: StrVec.new(),
            has_statuses: false,
            stack: Vec[i64].new(),
            cur_area: -1,
        }
    }

    /// Sets the explicit status vocabulary (call order preserved).
    pub fn statuses(mut self, items: StrVec) {
        self.has_statuses = true
        self.statuses = copy_strings(items)
    }

    /// Registers a display label for a status (call order, replaces existing).
    pub fn label(mut self, status_value: str, text: str) {
        var i: i64 = 0
        while i < self.labels.len() {
            if str.eq(self.labels[i].status, status_value) {
                self.labels[i].text = dup(text)
                return
            }
            i += 1
        }
        self.labels.push(BuilderLabel { status: dup(status_value), text: dup(text) })
    }

    /// Starts (or reopens) an area in map member order.
    pub fn area(mut self, key: str, name: str) {
        var found: i64 = -1
        var i: i64 = 0
        while i < self.areas.len() {
            if str.eq(self.areas[i].key, key) { found = i }
            i += 1
        }
        if found >= 0 {
            self.areas[found].name = dup(name)
            self.cur_area = found
        } else {
            self.areas.push(BuilderArea { key: dup(key), name: dup(name), nodes: Vec[i64].new() })
            self.cur_area = self.areas.len() - 1
        }
        self.stack.clear()
    }

    fn add_node(mut self, segment: str, to_parent: bool) -> i64 {
        let idx = self.nodes.len()
        self.nodes.push(BuilderNode { segment: dup(segment), fields: Vec[BuilderField].new(), children: Vec[i64].new() })
        if to_parent && self.stack.len() > 0 {
            let parent = self.stack[self.stack.len() - 1]
            self.nodes[parent].children.push(idx)
        } else {
            let a = self.cur_area
            if a >= 0 { self.areas[a].nodes.push(idx) }
        }
        self.stack.push(idx)
        idx
    }

    /// Adds a top-level node to the current area (closes any open subtree).
    pub fn node(mut self, segment: str) -> i64 {
        self.stack.clear()
        self.add_node(segment, false)
    }

    /// Adds a child under the current node.
    pub fn child(mut self, segment: str) -> i64 {
        self.add_node(segment, true)
    }

    /// Pops the current node so a sibling can be added to its parent.
    pub fn end(mut self) {
        if self.stack.len() > 0 { let _ = self.stack.pop() }
    }

    fn add_field(mut self, name: str, value: str, is_raw: bool) {
        if self.stack.len() == 0 { return }
        let top = self.stack[self.stack.len() - 1]
        self.nodes[top].fields.push(BuilderField { name: dup(name), is_raw: is_raw, value: dup(value) })
    }

    pub fn field_str(mut self, name: str, value: str) { self.add_field(name, value, false) }
    pub fn field_raw(mut self, name: str, raw_json: str) { self.add_field(name, raw_json, true) }
    pub fn status(mut self, value: str) { self.add_field("status", value, false) }
    pub fn does(mut self, value: str) { self.add_field("does", value, false) }
    pub fn expect(mut self, value: str) { self.add_field("expect", value, false) }
    pub fn entry(mut self, file: str) { self.add_field("entry", file, false) }
    pub fn entry_symbol(mut self, file: str, symbol: str) {
        self.add_field("entry", raw_entry_symbol(file, symbol), true)
    }
    pub fn depends_on(mut self, keys: StrVec) {
        self.add_field("dependsOn", raw_string_array(keys), true)
    }
    pub fn string_array(mut self, name: str, items: StrVec) {
        self.add_field(name, raw_string_array(items), true)
    }

    /// Builds the compact canonical JSON document (version, map, statuses, labels).
    pub fn document_root(self) -> str {
        var jb = JsonBuilder.new()
        jb.begin_obj()
        jb.kv_i64("version", 1)
        jb.key("map")
        jb.begin_obj()
        var ai: i64 = 0
        while ai < self.areas.len() {
            jb.key(self.areas[ai].key)
            jb.begin_obj()
            jb.kv_str("name", self.areas[ai].name)
            jb.key("nodes")
            jb.begin_obj()
            emit_builder_nodes(mut jb, self, self.areas[ai].nodes)
            jb.end_obj()
            jb.end_obj()
            ai += 1
        }
        jb.end_obj()
        jb.key("statuses")
        jb.begin_arr()
        if self.has_statuses {
            var si: i64 = 0
            while si < self.statuses.len() {
                jb.push_str(self.statuses.get(si))
                si += 1
            }
        } else {
            var derived = StrVec.new()
            collect_builder_statuses(self, mut derived)
            var di: i64 = 0
            while di < derived.len() {
                jb.push_str(derived.get(di))
                di += 1
            }
        }
        jb.end_arr()
        if self.labels.len() > 0 {
            jb.key("labels")
            jb.begin_obj()
            var li: i64 = 0
            while li < self.labels.len() {
                jb.kv_str(self.labels[li].status, self.labels[li].text)
                li += 1
            }
            jb.end_obj()
        }
        jb.end_obj()
        jb.finish()
    }

    /// Canonical JSON: declaration order preserved, two-space indent, trailing newline.
    pub fn canonical_json(self) -> str {
        let compact = self.document_root()
        let parsed = JsonDoc.parse(compact)
        let pretty: str = parsed.to_pretty(2)
        pretty + "\n"
    }
}

fn emit_builder_nodes(mut jb: JsonBuilder, b: Builder, ids: Vec[i64]) {
    var i: i64 = 0
    while i < ids.len() {
        let node_idx = ids[i]
        jb.key(b.nodes[node_idx].segment)
        jb.begin_obj()
        let fields = b.nodes[node_idx].fields
        var fi: i64 = 0
        while fi < fields.len() {
            let field = fields[fi]
            if field.is_raw {
                jb.kv_raw(field.name, field.value)
            } else {
                jb.kv_str(field.name, field.value)
            }
            fi += 1
        }
        let kids = b.nodes[node_idx].children
        if kids.len() > 0 {
            jb.key("children")
            jb.begin_obj()
            emit_builder_nodes(mut jb, b, kids)
            jb.end_obj()
        }
        jb.end_obj()
        i += 1
    }
}

fn collect_builder_statuses(b: Builder, mut out: StrVec) {
    var ai: i64 = 0
    while ai < b.areas.len() {
        collect_statuses_in(b, b.areas[ai].nodes, mut out)
        ai += 1
    }
}

fn collect_statuses_in(b: Builder, ids: Vec[i64], mut out: StrVec) {
    var i: i64 = 0
    while i < ids.len() {
        let node_idx = ids[i]
        let fields = b.nodes[node_idx].fields
        var fi: i64 = 0
        while fi < fields.len() {
            let field = fields[fi]
            if !field.is_raw && str.eq(field.name, "status") {
                push_unique(mut out, field.value)
            }
            fi += 1
        }
        collect_statuses_in(b, b.nodes[node_idx].children, mut out)
        i += 1
    }
}

// ---------------------------------------------------------------------------
// Declarative authoring surface (struct literals + named field builders)
// ---------------------------------------------------------------------------
//
// Grace 0.5.7 has no optional/default struct fields, no default parameters and
// no functional struct update (probes: `P { x: 1 }` -> error[missing_field];
// `P { x: 1, ..base }` -> error[missing_field]; `fn f(a: i64, b: i64 = 2)` ->
// arity_mismatch; call labels parse but are positional). The closest record-like
// form is a node call taking its fields as a declarative list, with the document
// itself a struct literal.

const FIELD_STR: i64 = 0
const FIELD_RAW: i64 = 1
const FIELD_CHILDREN: i64 = 2

/// One node field in declaration order: string, raw JSON, or nested children.
pub struct Field {
    pub name: str,
    pub kind: i64,
    pub value: str,
    pub children: Vec[Node],
}

/// One feature node: segment + fields in declaration order.
pub struct Node {
    pub segment: str,
    pub fields: Vec[Field],
}

/// One area: key, display name and top-level nodes.
pub struct Area {
    pub key: str,
    pub name: str,
    pub nodes: Vec[Node],
}

/// One status display label.
pub struct Label {
    pub status: str,
    pub text: str,
}

/// A whole canonical map document in declaration order.
pub struct MapDoc {
    pub statuses: StrVec,
    pub labels: Vec[Label],
    pub areas: Vec[Area],
}

pub fn field(take name: str, take value: str) -> Field {
    Field { name: name, kind: FIELD_STR, value: value, children: [] }
}

pub fn field_raw(take name: str, take raw_json: str) -> Field {
    Field { name: name, kind: FIELD_RAW, value: raw_json, children: [] }
}

pub fn status(take value: str) -> Field { field("status", value) }
pub fn does(take value: str) -> Field { field("does", value) }
pub fn expect(take value: str) -> Field { field("expect", value) }
pub fn entry(take file: str) -> Field { field("entry", file) }

pub fn entry_symbol(take file: str, take symbol: str) -> Field {
    field_raw("entry", raw_entry_symbol(file, symbol))
}

pub fn depends_on(take keys: StrVec) -> Field {
    field_raw("dependsOn", raw_string_array(keys))
}

pub fn string_array(take name: str, take items: StrVec) -> Field {
    field_raw(name, raw_string_array(items))
}

pub fn fields(take items: StrVec) -> Field {
    string_array("fields", items)
}

pub fn children(take nodes: Vec[Node]) -> Field {
    Field { name: "children", kind: FIELD_CHILDREN, value: "", children: nodes }
}

pub fn node(take segment: str, take field_list: Vec[Field]) -> Node {
    Node { segment: segment, fields: field_list }
}

pub fn area(take key: str, take name: str, take nodes: Vec[Node]) -> Area {
    Area { key: key, name: name, nodes: nodes }
}

pub fn label(take status_value: str, take text: str) -> Label {
    Label { status: status_value, text: text }
}

// ---------------------------------------------------------------------------
// Generic shape struct literals + comptime field reflection (C6)
// ---------------------------------------------------------------------------
//
// Grace 0.5.7 has no optional struct fields (error[missing_field] when a key is
// omitted), so a node shape declares exactly the keys present on its nodes, in
// canonical JSON key order. `feature[T](segment, spec)` reflects
// `Type.fields(T)` at comptime and emits one Field per declared field, so the
// literal's `key: value` order is the canonical JSON field order.
//
// Shape naming is systematic: `ShapeBase` carries status/does/entry/expect;
// `ShapeWith...` lists the extra keys in canonical order (`entrySymbol`
// replaces the string `entry` and emits the `entry: { file, symbol }` record;
// other extras are api, dependsOn, fields, gaps, children). The provided
// `Shape*` catalogue covers only 8 key combinations (`ShapeBase`,
// `ShapeWithDependsOn`, `ShapeWithFields`,
// `ShapeWithEntrySymbolDependsOnChildren`, `ShapeWithApi`, `ShapeWithChildren`,
// `ShapeWithApiChildren`, `ShapeWithGaps`); combinations such as api+dependsOn,
// entrySymbol+children without dependsOn, and fields+children are not provided
// and need a caller-declared shape struct. Any struct declared by a caller works
// with `feature[T]` as long as its field names and types match the reflection
// branches below: `str` for string fields, `StrVec` for `fields`/`gaps`/
// `dependsOn`, `Vec[Node]` for `children`, and an `EntrySymbol`-like struct with
// `file`/`symbol` fields for `entrySymbol`.

/// Nested `entry: { file, symbol }` value used by a shape's `entrySymbol` field.
pub struct EntrySymbol {
    pub file: str,
    pub symbol: str,
}

/// Leaf shape: status, does, entry, expect.
pub struct ShapeBase {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub expect: str,
}

/// Leaf shape that also depends on other nodes: status, does, entry, dependsOn, expect.
pub struct ShapeWithDependsOn {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub dependsOn: StrVec,
    pub expect: str,
}

/// Leaf shape that lists the data fields it owns: status, does, entry, fields, expect.
pub struct ShapeWithFields {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub fields: StrVec,
    pub expect: str,
}

/// Parent shape with an entry symbol, dependencies and children:
/// status, does, entrySymbol (emits entry record), dependsOn, expect, children.
pub struct ShapeWithEntrySymbolDependsOnChildren {
    pub status: str,
    pub does: str,
    pub entrySymbol: EntrySymbol,
    pub dependsOn: StrVec,
    pub expect: str,
    pub children: Vec[Node],
}

/// Shape with an API endpoint: status, does, entry, api, expect.
pub struct ShapeWithApi {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub api: str,
    pub expect: str,
}

/// Shape with children: status, does, entry, expect, children.
pub struct ShapeWithChildren {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub expect: str,
    pub children: Vec[Node],
}

/// Shape with an API endpoint and children: status, does, entry, api, expect, children.
pub struct ShapeWithApiChildren {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub api: str,
    pub expect: str,
    pub children: Vec[Node],
}

/// Shape with known gaps: status, does, entry, expect, gaps.
pub struct ShapeWithGaps {
    pub status: str,
    pub does: str,
    pub entry: str,
    pub expect: str,
    pub gaps: StrVec,
}

fn dup_fields(fs: Vec[Field]) -> Vec[Field] {
    var out: Vec[Field] = []
    var i: i64 = 0
    while i < fs.len() {
        let f = fs[i]
        let kids = dup_nodes(f.children)
        out.push(Field { name: dup(f.name), kind: f.kind, value: dup(f.value), children: kids })
        i += 1
    }
    out
}

fn dup_nodes(ns: Vec[Node]) -> Vec[Node] {
    var out: Vec[Node] = []
    var i: i64 = 0
    while i < ns.len() {
        let n = ns[i]
        let fs = dup_fields(n.fields)
        out.push(Node { segment: dup(n.segment), fields: fs })
        i += 1
    }
    out
}

/// Build one node from a shape struct literal; fields are reflected at comptime
/// in declaration order (string fields emit JSON strings, `fields`/`gaps`/
/// `dependsOn` emit JSON string arrays, `children` nests child nodes,
/// `entrySymbol` emits the `entry` file+symbol record).
pub fn feature[T](segment: str, spec: T) -> Node {
    var flds: Vec[Field] = []
    comptime for f in Type.fields(T) {
        comptime if f.name == "fields" || f.name == "gaps" || f.name == "dependsOn" {
            flds.push(string_array(dup(f.name), copy_strings(spec.(f))))
        } else if f.name == "children" {
            flds.push(children(dup_nodes(spec.(f))))
        } else if f.name == "entrySymbol" {
            let v = spec.(f)
            flds.push(entry_symbol(dup(v.file), dup(v.symbol)))
        } else {
            flds.push(field(dup(f.name), dup(spec.(f))))
        }
    }
    node(dup(segment), flds)
}

fn emit_node_fields(mut jb: JsonBuilder, field_list: Vec[Field]) {
    var fi: i64 = 0
    while fi < field_list.len() {
        let f = field_list[fi]
        if f.kind == FIELD_CHILDREN {
            if f.children.len() > 0 {
                jb.key("children")
                jb.begin_obj()
                emit_nodes_into(mut jb, f.children)
                jb.end_obj()
            }
        } else if f.kind == FIELD_RAW {
            jb.kv_raw(f.name, f.value)
        } else {
            jb.kv_str(f.name, f.value)
        }
        fi += 1
    }
}

fn emit_nodes_into(mut jb: JsonBuilder, nodes: Vec[Node]) {
    var i: i64 = 0
    while i < nodes.len() {
        let n = nodes[i]
        jb.key(n.segment)
        jb.begin_obj()
        emit_node_fields(mut jb, n.fields)
        jb.end_obj()
        i += 1
    }
}

fn collect_doc_statuses(areas: Vec[Area], mut out: StrVec) {
    var ai: i64 = 0
    while ai < areas.len() {
        collect_node_statuses(areas[ai].nodes, mut out)
        ai += 1
    }
}

fn collect_node_statuses(nodes: Vec[Node], mut out: StrVec) {
    var i: i64 = 0
    while i < nodes.len() {
        collect_field_statuses(nodes[i].fields, mut out)
        i += 1
    }
}

fn collect_field_statuses(field_list: Vec[Field], mut out: StrVec) {
    var fi: i64 = 0
    while fi < field_list.len() {
        let f = field_list[fi]
        if f.kind == FIELD_STR && str.eq(f.name, "status") {
            push_unique(mut out, f.value)
        } else if f.kind == FIELD_CHILDREN {
            collect_node_statuses(f.children, mut out)
        }
        fi += 1
    }
}

impl MapDoc {
    /// Builds the compact canonical JSON document (version, map, statuses, labels).
    pub fn document_root(self) -> str {
        var jb = JsonBuilder.new()
        jb.begin_obj()
        jb.kv_i64("version", 1)
        jb.key("map")
        jb.begin_obj()
        var ai: i64 = 0
        while ai < self.areas.len() {
            let a = self.areas[ai]
            jb.key(a.key)
            jb.begin_obj()
            jb.kv_str("name", a.name)
            jb.key("nodes")
            jb.begin_obj()
            emit_nodes_into(mut jb, a.nodes)
            jb.end_obj()
            jb.end_obj()
            ai += 1
        }
        jb.end_obj()
        jb.key("statuses")
        jb.begin_arr()
        if self.statuses.len() > 0 {
            var si: i64 = 0
            while si < self.statuses.len() {
                jb.push_str(self.statuses.get(si))
                si += 1
            }
        } else {
            var derived = StrVec.new()
            collect_doc_statuses(self.areas, mut derived)
            var di: i64 = 0
            while di < derived.len() {
                jb.push_str(derived.get(di))
                di += 1
            }
        }
        jb.end_arr()
        if self.labels.len() > 0 {
            jb.key("labels")
            jb.begin_obj()
            var li: i64 = 0
            while li < self.labels.len() {
                jb.kv_str(self.labels[li].status, self.labels[li].text)
                li += 1
            }
            jb.end_obj()
        }
        jb.end_obj()
        jb.finish()
    }

    /// Canonical JSON: declaration order preserved, two-space indent, trailing newline.
    pub fn canonical_json(self) -> str {
        let compact = self.document_root()
        let parsed = JsonDoc.parse(compact)
        let pretty: str = parsed.to_pretty(2)
        pretty + "\n"
    }
}

