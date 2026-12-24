pub
fn name Color c => string
    let r = match c
        Color::Red => do "red"
        Color::Blue => do "blue"
    ;
    return r
;
