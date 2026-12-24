// expect: multiline_call.ha:9: extra ;, there is no open block to close. `main` was already closed on line 8
fn add int a, int b => int doremi a + b
fn main =>
    let a = add(1,
        2)
    let b = add(a,
        4)
;
;
