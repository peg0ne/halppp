// expect: stray_semicolon.ha:9: `let` can't be outside of a function or class
// expect: `main` was closed on line 8, if this belongs in it there is a ; too many before it
fn main =>
    let a = 1
    if a > 0
        a += 1
    ;
    ;
    let b = 2
;
