// must fail: a default function parameter is not applied at the call site.
fn f(a: i64, b: i64 = 2) -> i64 { a + b }
fn main() -> i64 { let _ = f(1); 0 }
