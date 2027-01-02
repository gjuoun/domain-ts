// must fail: @derive(Default) + ..P.default() does not supply missing fields.
@derive(Default)
struct P { pub x: i64, pub y: i64 }
fn main() -> i64 { let _ = P { x: 5, ..P.default() }; 0 }
