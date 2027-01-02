// must fail: a handler operation parameter is borrowed; take does not move it.
use std.str
effect Fill { sync fn put(value: str) }
fn eat(take s: str) -> i64 { str.len(s) }
fn feature(take segment: str, body: fn() -> () with Fill) -> i64 {
    var n: i64 = 0
    handle { body() } with Fill {
        sync fn put(take value: str) { n += eat(value) }
    }
    n
}
fn main() -> i64 {
    let _ = feature("x", || { Fill.put("hi") })
    0
}
