get => ../lib/print
inc => [vector, ctime, type_traits]

struct Pair<T>
    T a
;

struct Flag
    bool on = false
    Flag bool b => do on = b
;

// A C style type is a field, not a struct inside of the class
class Outer
pub
    struct tm t
    struct tm first = {}
    struct tm* p = nullptr
    struct Pair<int> pair = {}
    struct Flag flag = std::is_integral_v<int>
    extend => modules/ctypes
    fn day => int
        t.tm_mday = 7
        return t.tm_mday
    ;
;

fn main =>
    let a = Outer()
    println(a.day())
    println(a.first.tm_mday)
    println(a.p == nullptr)
    println(a.pair.a)
    println(a.last_day())
    println(a.flag.on)
;
