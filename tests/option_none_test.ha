get => ../lib/[print, option]

// value_unsafe() on a None stops the program
fn main =>
    let some = Some(42)
    println(some.value_unsafe())
    let none = None<int>()
    println(none.value_or(7))
    println(none.value_unsafe())
    println("not reached")
;
