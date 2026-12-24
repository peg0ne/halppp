get => ../lib/[print, option]
inc => vector

fn show int x => int
    println($"select {x}")
    return x * 10
;

// select must only run for the items that where let through
fn main =>
    vector<int> numbers = {0, 1, 2, 3}
    let big = map<int>(numbers)
        .where(x => x > 1)
        .select(x => show(x))
        .where(x => x > 20)
        .select(x => x + 1)
    foreach b in big do println($"kept {b}")
;
