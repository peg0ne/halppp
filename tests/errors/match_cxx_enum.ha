// expect: match_cxx_enum.ha:9: the result is used, so it needs a _ case
raw namespace ext { enum class Mode { A, B }; }
enum Mode
    Aa,
    Bb,
;
fn main =>
    let m = ext::Mode::B
    let r = match m
        ext::Mode::A => do 1
    ;
;
