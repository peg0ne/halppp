// expect: modules/paint.ha:2: missing Color::Blue, add it or a _ case
enum Color
    Red,
    Blue,
;
class Paint
pub
    extend => modules/paint
;
fn main =>
    let p = Paint()
;
