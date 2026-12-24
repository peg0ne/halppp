// expect: modules/with_class.ha:4: `class` can't be inside of Outer, move it out of the extend file
class Outer
    extend => modules/with_class
;
fn main =>
    let a = Outer()
    a.bye()
;
