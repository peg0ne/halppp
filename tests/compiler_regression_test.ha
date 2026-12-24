get => ../lib/print
inc => map, vector

enum Color
    Red,
    Green,
    Blue
;

class Counter
pub
    static int count = 0
    static const int LIMIT = 10
    Counter => do count++
;

class Box<T>
pub
    static int made = 0
    T value
    Box T v =>
        value = v
        made++
    ;
;

fn items int *calls => vector<int>
    (*calls)++
    return {1, 2, 3}
;

fn nested => vector<vector<int>>
    vector<vector<int>> v = {{1, 2}}
    return v
;

fn greet string name = "world" => string
    return $"hello {name}"
;

fn main =>
    int xx = 3
    let value = xx + 1
    // string interpolation with quotes inside the braces
    map<string,int> m = {}
    m["k"] = 2
    println($"{value} {m["k"]}")
    // comparisons are not typed after their first literal
    let same = "abc" == "abc"
    println($"{same}")
    // last enum member without trailing comma
    let c = Color::Blue
    // advanced conditions with multi-token operands
    if c =|= Color::Red : Color::Blue do println("any-equals ok")
    if value =!= value - 1 : value + 1 do println("all-not-equals ok")
    // static members with initialisers
    let a = Counter()
    let b = Counter()
    println($"{Counter::count} {Counter::LIMIT}")
    // nested template return types
    println($"{nested()[0].size()}")
    // match: default as first arm, advanced conditional arms
    match value
        _ => do println("default-first ok")
    ;
    match value
        =|= 1 : 4 => do println("match any-equals ok")
        _ => do println("match bad")
    ;
    // negative case labels
    int n = -1
    switch n
    case -1 dobr println("negative case ok")
    default do break
    ;
    // unary operators keep their spacing
    int five = 5
    int six = five - -1
    int dec = five
    dec++
    --dec
    println($"{six} {dec}")
    // foreach evaluates its collection once
    int calls = 0
    let total = 0
    foreach x in items(&calls) do total += x
    println($"{total} {calls}")
    // statics in template classes
    let bi = Box<int>(1)
    let bs = Box<string>("s")
    println($"{Box<int>::made} {Box<string>::made}")
    // default arguments are only given on the declaration
    println($"{greet()} {greet("bob")}")
    // {{ and }} are literal braces in interpolated strings
    println($"{{{six}}}")
    // names that start with a switch keyword
    let default_size = 1
    default_size = 2
    let cases = 1
    cases += 2
    switch default_size
    case 2
        default_size += cases
        break
    default
        default_size = 0
    ;
    println($"{default_size} {cases}")
;
