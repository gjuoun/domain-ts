// compiles and runs: call labels parse but are positional/ignored.
use std.io
use std.str
fn f(a: i64, b: i64) -> i64 { a * 10 + b }
fn main() -> i64 {
    io.println(str.from_i64(f(b: 2, a: 1)))
    io.println(str.from_i64(f(zzz: 2, qqq: 1)))
    0
}
