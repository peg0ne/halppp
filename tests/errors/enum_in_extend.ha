// expect: modules/with_enum.ha:4: `enum` can't be inside of Outer, move it out of the extend file
class Outer
    extend => modules/with_enum
;
fn main =>
    let a = Outer()
    a.bye()
;
