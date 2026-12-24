// expect: enum_in_class.ha:5: `enum` can't be inside of Outer. Move it out, or close Outer with a ; before it
class Outer
    int x = 1

    enum Inner
        Aa,
    ;
;
fn main =>
    let a = Outer()
;
