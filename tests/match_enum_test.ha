get => ../lib/print
get => modules/geometry

enum Color
    Red,
    Green,
    Blue,
;

fn loud string s => string
    println($"loud {s}")
    return s
;

// A match on every value of an enum doesn't need a _
fn name_of Color c => string
    let name = match c
        Color::Red => do "red"
        =|= Color::Green : Color::Blue => do "cold"
    ;
    return name
;

fn number_of Color c => int
    return match c
        Color::Red => do 1
        Color::Green => do 2
        Color::Blue =>
            let three = 3
            three
        ;
    ;
;

fn main =>
    println(name_of(Color::Red))
    println(name_of(Color::Blue))
    println(number_of(Color::Green))
    println(number_of(Color::Blue))
    // Only the case that matches runs
    let c = Color::Green
    let l = match c
        Color::Red => do loud("red")
        Color::Green => do loud("green")
        Color::Blue => do loud("blue")
    ;
    println(l)
    let size = 0
    size = match c
        Color::Red => do 10
        Color::Green => do 20
        _ => do 30
    ;
    println(size)
    // The result isn't used, so values can be left out
    match c
        Color::Red => do println("not printed")
    ;
    let kind = geometry::Kind::Circle
    let sides = match kind
        geometry::Kind::Circle => do 0
        geometry::Kind::Square => do 4
    ;
    println(sides)
    println(spaced(Color::Blue))
;

// Comments and blank lines don't count as cases
fn spaced Color c => int
    return match c

        // first
        Color::Red => do 1

        // second
        Color::Green => do 2


        Color::Blue => do 3

    ;
;
