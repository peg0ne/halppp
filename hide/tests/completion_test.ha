// Checks hide's completion engine without a terminal: build with `halppp completion_test.ha -r`
// and run `./completion_test` from this folder.
inc => thread
get => ncurses, option, bounds, dictionary, json, ngui
get => math, files, stringextensions, list, regex, linq, print
get => ../src/components/highlighter/[Syntax, Highlighter]
get => ../src/components/Completion

class CompletionTest
pub
    static int failures
    static List<string> text
    static fn sample => vector<string>
        return {
            "class Shape",
            "    int _sides = 3",
            "    string _name = \"\"",
            "    Vector *_origin",
            "    fn helper => int doremi 1",
            "pub",
            "    static int count",
            "    Shape string name =>",
            "        _name = name",
            "    ;",
            "    fn area int scale => double",
            "        let ratio = 2",
            "        ",
            "    ;",
            "    fn name => string doremi _name",
            "    fn origin => Vector* doremi _origin",
            ";",
            "class Square => Shape",
            "pub",
            "    fn diagonal => double doremi 1.4",
            ";",
            "enum Colour",
            "    Red,",
            "    Green,",
            ";",
            "fn make_square => Square doremi Square()",
            "fn main =>",
            "    let sq = Square()",
            "    let s = new Shape(\"x\")",
            "    List<string> words = List<string>()",
            "    let squares = vector<Square>()",
            "    let total = sq.area(2)",
            "    foreach q in squares",
            "        ",
            "    ;",
            "    ",
            ";"
        }
    ;
    // Completes `typed` at the end of line `y` (replacing what is there) and returns the result
    static fn run int y, string typed => CompletionResult
        text = List<string>(sample())
        let indent = ""
        for i until CodeParse::indent_of(text.at(y)) do indent += " "
        text.set(y, $"{indent}{typed}")
        return Completion::complete(&text, "sample.ha", y, text.at(y).size(), vector<string>({"let", "fn", "foreach"}))
    ;
    static fn words CompletionResult r => vector<string>
        vector<string> out = {}
        foreach m in r.matches do out.push_back(m.word)
        return out
    ;
    static fn has vector<string> ws, string w => bool
        foreach x in ws
            if x == w doremi true
        ;
        return false
    ;
    static fn check bool ok, string name, CompletionResult r =>
        let shown = ""
        foreach i, m in r.matches
            if i >= 12 do break
            shown += $" {string(1, m.kind)}:{m.word}[{m.detail}]"
        ;
        if ok
            println(env("VERBOSE").is_some() ? $"PASS {name} ->{shown}" : $"PASS {name}")
            return
        ;
        failures++
        println($"FAIL {name} ->{shown}")
    ;
    static fn expect_members int y, string typed, vector<string> wanted, vector<string> unwanted =>
        let r = run(y, typed)
        let ws = words(r)
        let ok = r.is_member
        foreach w in wanted
            if !has(ws, w) do ok = false
        ;
        foreach w in unwanted
            if has(ws, w) do ok = false
        ;
        check(ok, $"'{typed}' members", r)
    ;
    // Puts `line_text` on line y, asks where the word at column x is defined
    static fn expect_definition int y, string line_text, int x, string name, int line, string owner =>
        text = List<string>(sample())
        let indent = ""
        for i until CodeParse::indent_of(text.at(y)) do indent += " "
        text.set(y, $"{indent}{line_text}")
        let sites = Completion::definitions(&text, "sample.ha", y, indent.size() + x)
        let ok = sites.size() > 0 && sites[0].name == name && sites[0].line == line && sites[0].owner == owner
        let shown = ""
        foreach site in sites do shown += $" {site.owner}.{site.name}@{site.file}:{site.line}"
        if ok
            println($"PASS definition of {name}")
            return
        ;
        failures++
        println($"FAIL definition of {name} ->{shown}")
    ;
    static fn expect_first int y, string typed, string first, char kind =>
        let r = run(y, typed)
        let ok = r.matches.size() > 0 && r.matches[0].word == first && r.matches[0].kind == kind
        check(ok, $"'{typed}' -> {first}", r)
    ;
;

fn main =>
    // Let the project index (this folder + the halppp library) finish
    let empty = List<string>(vector<string>({""}))
    for i until 200
        Completion::complete(&empty, "sample.ha", 0, 0, {})
        if !Completion::has_pending && Completion::project_ext == "ha" do break
        raw std::this_thread::sleep_for(std::chrono::milliseconds(50));
    ;
    let in_main = 35
    let in_foreach = 33
    let in_area = 12
    CompletionTest::expect_members(in_main, "sq.", {"diagonal", "area", "name", "origin"}, {"helper", "_sides", "count"})
    CompletionTest::expect_members(in_main, "s->", {"area", "name", "origin"}, {"diagonal", "helper"})
    CompletionTest::expect_members(in_foreach, "q.", {"diagonal", "area"}, {"helper"})
    CompletionTest::expect_members(in_main, "make_square().", {"diagonal"}, {})
    CompletionTest::expect_members(in_main, "Colour::", {"Red", "Green"}, {})
    CompletionTest::expect_members(in_main, "Shape::", {"count"}, {"area"})
    CompletionTest::expect_members(in_main, "s->origin()->", {"x", "y", "add"}, {})
    CompletionTest::expect_members(in_main, "words.", {"add", "size", "at"}, {})
    CompletionTest::expect_members(in_main, "sq.name().", {"size", "substr"}, {})
    CompletionTest::expect_members(in_main, "words.at(0).", {"size", "substr"}, {})
    CompletionTest::expect_members(in_main, "words[0].", {"size"}, {})
    CompletionTest::expect_members(in_area, "this->", {"helper", "_sides", "area"}, {"diagonal"})
    CompletionTest::expect_members(in_area, "_origin->", {"x", "y"}, {})
    CompletionTest::expect_first(in_main, "sq.ar", "area", 'f')
    CompletionTest::expect_first(in_main, "tot", "total", 'v')
    CompletionTest::expect_first(in_main, "mksq", "make_square", 'f')
    CompletionTest::expect_first(in_area, "ra", "ratio", 'v')
    CompletionTest::expect_first(in_area, "_na", "_name", 'v')
    CompletionTest::expect_first(in_area, "hel", "helper", 'f')
    CompletionTest::expect_first(in_main, "let x = new Sq", "Square", 'c')
    CompletionTest::expect_first(in_main, "fo", "foreach", 'k')
    // `<` after a value is a comparison, after a type a generic
    CompletionTest::expect_first(in_main, "if sq<tot", "total", 'v')
    CompletionTest::expect_first(in_main, "let x = vector<Squ", "Square", 'c')

    let total = CompletionTest::run(in_main, "tot").matches
    CompletionTest::check(total.size() > 0 && total[0].detail == "double", "local type shown", CompletionTest::run(in_main, "tot"))
    let none = CompletionTest::run(in_main, "unknown_thing.")
    CompletionTest::check(none.matches.size() == 0, "unresolved receiver shows nothing", none)
    let number = CompletionTest::run(in_main, "let n = 1.")
    CompletionTest::check(number.matches.size() == 0, "number dot shows nothing", number)

    // Edits are picked up line by line: a word typed on another line appears, and goes when removed
    let vanishing = string("zq") + "_vanish"
    CompletionTest::text = List<string>(CompletionTest::sample())
    CompletionTest::text.set(in_foreach, $"        {vanishing}")
    CompletionTest::text.set(in_main, "    zq_v")
    let seen = Completion::complete(&CompletionTest::text, "sample.ha", in_main, 8, {})
    CompletionTest::check(CompletionTest::has(CompletionTest::words(seen), vanishing), "word from an edited line", seen)
    let gone = CompletionTest::run(in_main, "zq_v")
    CompletionTest::check(!CompletionTest::has(CompletionTest::words(gone), vanishing), "word from a reverted line is gone", gone)

    // Go-to-definition
    CompletionTest::expect_definition(31, "let total = sq.area(2)", 17, "area", 11, "Shape")
    CompletionTest::expect_definition(31, "let total = sq.area(2)", 13, "sq", 28, "")
    CompletionTest::expect_definition(in_area, "_name", 2, "_name", 3, "Shape")
    CompletionTest::expect_definition(in_main, "make_square()", 3, "make_square", 26, "")
    CompletionTest::expect_definition(in_main, "Colour::Red", 9, "Red", 23, "Colour")
    CompletionTest::expect_definition(in_main, "Square()", 2, "Square", 18, "")
    // Inside Shape, an untyped receiver must not narrow `name` to Shape's own member
    let unknown = CompletionTest::run(in_area, "mystery.name")
    CompletionTest::text.set(in_area, "        mystery.name")
    let sites = Completion::definitions(&CompletionTest::text, "sample.ha", in_area, 17)
    let has_other = false
    foreach site in sites
        if site.owner != "Shape" do has_other = true
    ;
    CompletionTest::check(has_other, "unknown receiver offers every definition", unknown)

    // A class starting with a fn: its body's locals are not fields, the real field is
    vector<string> k_lines = {"class K", "pub", "    fn f =>", "        int local = 0", "    ;", "    int real_field = 1", ";"}
    unordered_map<string, vector<DefinitionSite>> k_sites = {}
    Completion::collect_sites(&k_lines, "k.ha", &k_sites)
    let field_ok = k_sites.count("real_field") > 0 && k_sites["real_field"][0].owner == "K" && k_sites.count("local") == 0
    CompletionTest::check(field_ok, "fields of a class that starts with a fn", CompletionResult())
    // `//` inside a string is not a comment
    let stripped = CodeParse::strip_comment("fn fetch string url = \"http://x\" => Response // note")
    CompletionTest::check(stripped == "fn fetch string url = \"http://x\" => Response ", "quoted // kept", CompletionResult())
    let sig = FnSignature()
    CodeParse::parse_fn("fn fetch string url = \"http://x\" => Response", &sig)
    CompletionTest::check(sig.ret == "Response", "return type after a quoted //", CompletionResult())

    println(CompletionTest::failures == 0 ? "all passed" : $"{CompletionTest::failures} failed")
    exit(CompletionTest::failures == 0 ? 0 : 1)
;
