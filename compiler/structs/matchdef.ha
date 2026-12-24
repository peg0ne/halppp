struct MatchLines
    vector<string> lines = {}
    MatchLines => do return
    MatchLines vector<string> lines =>
        this->lines = lines
    ;
;

// A match without _ whose result is used, and only has enum values as cases.
// Checked when every file is parsed, the enum can be declared after the match
struct EnumMatch
    string enum_name = EMPTY
    vector<string> values = {}
    string place = EMPTY
    bool is_let = false
    EnumMatch => do return
;

struct MatchDef
    string matcher_expr = EMPTY
    vector<string> statments = {}
    vector<MatchLines> lines = {}
    Option<string> id = None<string>()
    bool is_let = false
    vector<string> operators = {}
    bool is_return = false
    // Every value of an enum has a case, so there is no _ to fall back on
    bool is_exhaustive = false
    MatchDef => do return
    MatchDef string matcher_expr, vector<string> statments, vector<MatchLines> lines, Option<string> id, bool is_let, vector<string> operators =>
        this->matcher_expr = matcher_expr
        this->statments = statments
        this->lines = lines
        this->id = id
        this->is_let = is_let
        this->operators = operators
    ;
    fn to_cpp => string
        let matcher = ""
        select returner from id
            if is_let
                let type_from = -1
                foreach i, statment in statments
                    if statment == "_" dobr type_from = i
                ;
                if type_from == -1
                    // Without a _ the type comes from a case, a one-line one can't depend on its block
                    type_from = 0
                    foreach i, arm in lines
                        if arm.lines.size() == 1 dobr type_from = i
                    ;
                ;
                let l = lines[type_from]
                let initial = l.lines[l.lines.size() - 1]
                // auto would make a string literal a const char*, which the other arms can't assign to
                let code = strip_line_directives(initial)
                let first = code.find_first_not_of(" \t\n")
                let is_literal = first != string::npos && code[first] == '"'
                if is_literal do matcher += $"string {returner}{LINE_END}"
                else
                    matcher += $"auto {returner} = halppp_start_value([&]() "
                    matcher += "{ return " + initial + "});\n"
                ;
            ;
        ;
        matcher += "{"
        matcher += $"\n{TAB}auto _match_expr_ = {matcher_expr}{LINE_END}"
        foreach i, statment in statments
            let condition = operators[i].size() == 0 ? statment : $"_match_expr_ {operators[i]} {statment}"
            if statment == "_" do condition = "true"
            if i == 0 do matcher += $"if ({condition}) {BLOCK_START}"
            elif statment != "_" do matcher += $"else if ({condition}) {BLOCK_START}"
            else do matcher += "else {\n"
            let s_lines = lines[i]
            foreach j, line in s_lines.lines
                if j == s_lines.lines.size() - 1
                    select returner from id
                        matcher += $"{returner} = "
                    ;
                    if is_return do matcher += "return "
                ;
                matcher += $"{line}\n"
            ;
            matcher += "}\n"
        ;
        // Only a number that isn't any of the enum's values gets here
        if is_exhaustive do matcher += "else { __builtin_abort(); }\n"
        matcher += "}\n"
        return matcher
    ;
;

// `let x = match` declares x before the cases run. An empty value gives it the right type
// without running a case. Types that can't be empty have to start as the value of one
fn match_helper => string
    let h = "template <class F> auto halppp_start_value(F make) {\n"
    h += "    using T = decltype(make());\n"
    h += "    if constexpr (std::is_default_constructible_v<T>) return T{};\n"
    h += "    else return make();\n"
    h += "}\n"
    return h
;
