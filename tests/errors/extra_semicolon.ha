// expect: extra_semicolon.ha:7: extra ;, there is no open block to close
// expect: `one` was already closed on line 6
fn one => int
    let a = 1
    return a
;
;
fn main =>
    one()
;
