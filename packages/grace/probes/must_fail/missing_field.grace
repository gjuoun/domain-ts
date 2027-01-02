// must fail: a struct literal must list every field (no optional-field omission).
struct P { pub x: i64, pub y: i64 }
fn main() -> i64 { let _ = P { x: 1 }; 0 }
