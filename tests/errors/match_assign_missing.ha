// expect: match_assign_missing.ha:5: missing Color::Blue, add it or a _ case
fn main =>
    let c = Color::Red
    let n = 0
    n = match c
        Color::Red => do 1
        Color::Green => do 2
    ;
;

// declared after the match
enum Color
    Red,
    Green,
    Blue,
;
