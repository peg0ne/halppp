get => ../lib/print

enum Color
    Red,
    Blue,
;

// Methods from an extend file follow the same match rules
class Paint
pub
    extend => modules/paint
;

fn main =>
    let p = Paint()
    println(p.name(Color::Red))
    println(p.name(Color::Blue))
;
