// expect: modules/with_struct.ha:4: `struct` can't be inside of Outer, move it out of the extend file
class Outer
    extend => modules/with_struct
;
fn main =>
    let a = Outer()
    a.bye()
;
