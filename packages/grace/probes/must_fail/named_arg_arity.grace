// must fail: a call label does not stand in for a missing positional argument.
fn f(a: i64, b: i64) -> i64 { a * 10 + b }
fn main() -> i64 { let _ = f(b: 2); 0 }
