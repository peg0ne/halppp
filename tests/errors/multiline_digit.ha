// expect: Identifiers cannot contain numbers: var1... (line 11)
raw // a raw line

fn add int a, int b => int doremi a + b
fn main =>
    let a = add(1,
        2)
    let s = "two
lines"
    // comment
    let var1 = 1
;
