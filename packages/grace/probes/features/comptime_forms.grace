// compiles and runs: comptime fn and comptime { ... } blocks work on 0.5.7.
use std.io
use std.str
comptime fn double(n: i64) -> i64 { n * 2 }
fn main() -> i64 {
    let a = comptime double(21)
    let b = comptime { 3 * 4 }
    io.println(str.from_i64(a) + ":" + str.from_i64(b))
    0
}
