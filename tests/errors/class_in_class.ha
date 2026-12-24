// expect: class_in_class.ha:5: `class` can't be inside of Outer. Move it out, or close Outer with a ; before it
class Outer
    int x = 1

    class Inner
        int z = 1
    ;
;
fn main =>
    let a = Outer()
;
