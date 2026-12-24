// expect: struct_in_class.ha:5: `struct` can't be inside of Outer. Move it out, or close Outer with a ; before it
class Outer
    int x = 1

    struct Inner
        int z = 1
    ;
;
fn main =>
    let a = Outer()
;
