// expect: extra_semicolon_named.ha:9: `fn` comes after the end of `named => shapes`, which was closed on line 8
// expect: there is a ; too many before it
named => shapes

fn one => int
    return 1
;
;
fn two => int
    return 2
;
