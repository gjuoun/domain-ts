// must fail: ..base is parsed but does not supply missing fields.
struct P { pub x: i64, pub y: i64 }
fn main() -> i64 { let base = P { x: 1, y: 2 }; let _ = P { x: 5, ..base }; 0 }
