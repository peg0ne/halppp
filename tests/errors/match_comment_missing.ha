// expect: match_comment_missing.ha:8: missing Color::Blue, add it or a _ case
enum Color
    Red,
    Green,
    Blue,
;
fn number_of Color c => int
    return match c
        // first
        Color::Red => do 1

        Color::Green => do 2
    ;
;
fn main =>
    number_of(Color::Red)
;
