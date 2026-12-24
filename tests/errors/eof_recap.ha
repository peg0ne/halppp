// expect: 6 >> while getchar () != EOF do n ++
// expect: 7 >> let n = 2
inc => cstdio
fn main =>
    let n = 0
    while getchar() != EOF do n++
    let n = 2
;
