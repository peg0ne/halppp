get => ../lib/print
inc => vector

class Point
    int x
pub
    Point int a =>
        x = a
    ;
    fn get_x => int doremi x
;

fn loud int n => int
    println($"loud {n}")
    return n
;

// The _ case of a let only runs when no other case matches
fn pick int n => int
    let r = match n
        1 => do 10
        2 => do loud(20)
        _ => do loud(0)
    ;
    return r
;

fn main =>
    println(pick(1))
    println(pick(2))
    println(pick(3))
    // No other case gives a value here, so _ must not run either
    foreach n in vector<int>{1, 2}
        let r = match n
            1 =>
                println("skipped")
                continue
                0
            ;
            _ => do loud(n)
        ;
        println(r)
    ;
    // A class that can't be created without arguments
    let p = match 1
        1 => do Point(5)
        _ => do Point(0)
    ;
    println(p.get_x())
    let half = match 1
        1 => do 1
        _ => do 0.5
    ;
    println(half / 2)
    // A _ that jumps only does so when it is the case that runs
    foreach n in vector<int>{1, 2, 3}
        let odd = match n % 2
            1 => do n
            _ => doco 0
        ;
        println($"odd {odd}")
    ;
;
