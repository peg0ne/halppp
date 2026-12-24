// expect: modules/extra.ha:5: extra ;, there is no open block to close
class A
    extend => modules/extra
;
fn main =>
    let a = A()
    a.bye()
;
