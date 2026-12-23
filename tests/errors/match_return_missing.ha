// expect: match_return_missing.ha:9: missing Color::Blue, add it or a _ case
enum Color
    Red,
    Green,
    Blue,
;

fn number_of Color c => int
    return match c
        =|= Color::Red : Color::Green => do 1
    ;
;

fn main =>
    number_of(Color::Red)
;
