// must fail: a struct literal may not name a field the struct does not declare.
struct P { pub x: i64 }
fn main() -> i64 { let _ = P { x: 1, y: 2 }; 0 }
