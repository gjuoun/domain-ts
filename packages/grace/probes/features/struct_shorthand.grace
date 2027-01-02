// compiles and runs: struct literal field shorthand P { x, y } works.
use std.io
use std.str
struct P { pub x: i64, pub y: i64 }
fn main() -> i64 {
    let x: i64 = 1
    let y: i64 = 3
    let p = P { x, y }
    io.println(str.from_i64(p.x * 10 + p.y))
    0
}
