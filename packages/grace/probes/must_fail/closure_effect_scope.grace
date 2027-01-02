// must fail: a closure whose body calls an effect needs that effect in lexical scope.
effect Fill { sync fn put(value: str) }
fn feature(take segment: str, body: fn() -> () with Fill) -> i64 {
    handle { body() } with Fill {
        sync fn put(value: str) {}
    }
    0
}
fn build() -> i64 {
    feature("x", || { Fill.put("hi") })
}
fn main() -> i64 {
    let _ = build()
    0
}
