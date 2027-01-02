// must fail: a default written on a struct field is not applied.
struct P { pub x: i64, pub y: i64 = 2 }
fn main() -> i64 { let _ = P { x: 1 }; 0 }
