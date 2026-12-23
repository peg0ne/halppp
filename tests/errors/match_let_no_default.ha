// expect: match_let_no_default.ha:4: the result is used, so it needs a _ case
fn main =>
    let a = 1
    let n = match a
        1 => do 1
    ;
;
