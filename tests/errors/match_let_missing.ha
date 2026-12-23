// expect: match_let_missing.ha:12: missing Color::Green, Color::Blue, add it or a _ case
enum Color
    Red,
    Green,
    Blue,
;

fn main =>
    let c = Color::Red

    // a comment
    let n = match c
        Color::Red => do 1
    ;
;
