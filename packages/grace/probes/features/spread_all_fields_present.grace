// compiles and runs: ..base parses when all fields are already given; it ignores base.
use std.io
use std.str
struct P { pub x: i64, pub y: i64 }
fn main() -> i64 {
    let base = P { x: 1, y: 2 }
    let p = P { x: 5, y: base.y, ..base }
    io.println(str.from_i64(p.x * 10 + p.y))
    0
}
