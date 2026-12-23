get => ../lib/[print, option]

// Debug builds stop with the line of the call when value_unsafe() is used on a None
fn main =>
    let some = Some(42)
    println(some.value_unsafe())
    let none = None<int>()
    println(none.value_or(7))
    println(none.value_unsafe())
    println("not reached")
;
