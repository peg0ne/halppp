inc => unordered_map, filesystem

// A member of a class, struct or enum.
// kind: 'f' fn, 'v' field, 'e' enum value. visibility: 'u' public, 'o' protected, 'r' private
struct MemberInfo
    string name = ""
    char kind = 'v'
    string type = ""
    string detail = ""
    bool is_static = false
    char visibility = 'u'
    MemberInfo => do return
    MemberInfo string name, char kind, string type, string detail, bool is_static, char visibility =>
        this->name = name
        this->kind = kind
        this->type = type
        this->detail = detail
        this->is_static = is_static
        this->visibility = visibility
    ;
;

// kind: 'c' class, 's' struct, 'e' enum
struct ClassInfo
    string name = ""
    char kind = 'c'
    vector<string> generics = {}
    vector<string> bases = {}
    vector<MemberInfo> members = {}
    // Files pulled into the class body with `extend =>`
    vector<string> extended = {}
    ClassInfo => do return
;

// A parsed `fn` line
struct FnSignature
    string name = ""
    string generics = ""
    string args = ""
    string ret = ""
    bool is_static = false
    char visibility = ' '
    FnSignature => do return
;

// Text helpers for reading halppp source without compiling it
class CodeParse
pub
    static fn is_word_char int ch => bool doremi ch == '_' || (ch > 0 && ch < 128 && isalnum(ch))
    static fn is_identifier string s => bool
        if s.size() == 0 || isdigit(s[0]) doremi false
        foreach ch in s
            if !is_word_char(ch) doremi false
        ;
        return true
    ;
    static fn trim string s => string
        int start = 0
        int end = s.size()
        while start < end && (s[start] == ' ' || s[start] == '\t') do start++
        while end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r') do end--
        return s.substr(start, end - start)
    ;
    static fn indent_of string line => int
        int n = 0
        foreach ch in line
            if ch == ' ' do n++
            elif ch == '\t' do n += 4
            else do break
        ;
        return n
    ;
    static fn leading_word string s => string
        int end = 0
        while end < s.size() && is_word_char(s[end]) do end++
        return s.substr(0, end)
    ;
    static fn starts_with_word string s, string word => bool
        if s.size() < word.size() || s.compare(0, word.size(), word) != 0 doremi false
        return s.size() == word.size() || !is_word_char(s[word.size()])
    ;
    // Cuts a `//` comment, but not a `//` inside "..." or '...'
    static fn strip_comment string s =>  string
        char quote = 0
        for i until s.size()
            let ch = s[i]
            if quote != 0
                if ch == '\\' doco i++
                if ch == quote do quote = 0
                continue
            ;
            if ch == '"' || ch == '\'' doco quote = ch
            if ch == '/' && i + 1 < s.size() && s[i + 1] == '/' doremi s.substr(0, i)
        ;
        return s
    ;
    static fn extension string path => string
        let dot = path.rfind('.')
        if dot == string::npos doremi ""
        let slash = path.rfind('/')
        if slash != string::npos && slash > dot doremi ""
        return path.substr(dot + 1)
    ;
    static fn directory_of string path => string
        let slash = path.rfind('/')
        return slash == string::npos ? "." : path.substr(0, slash)
    ;
    static fn canonical string path => string
        raw try { return std::filesystem::weakly_canonical(std::filesystem::path(path)).string(); } catch (...) { return path; }
    ;
    static fn is_keyword string w => bool
        if w =|= "let" : "if" : "elif" : "else" : "while" : "for" : "foreach" : "loop" : "return" : "switch" : "case" : "default" : "select" : "match" : "do" : "dore" : "dobr" : "doco" : "doremi" : "break" : "continue" : "get" : "inc" : "use" : "extend" : "fn" : "class" : "struct" : "enum" : "pub" : "private" : "protected" : "static" : "raw" : "compiler" : "new" : "delete" : "true" : "false" : "this" : "until" : "in" : "from" : "goto" : "throw" : "try" : "catch" doremi true
        return false
    ;

    // Index of the bracket closing the one at `at` (same kind), -1 when unbalanced
    static fn matching_close string s, int at => int
        let open = s[at]
        let close = open == '(' ? ')' : (open == '[' ? ']' : '>')
        int depth = 0
        for i until s.size() - at
            let ch = s[at + i]
            if ch == open do depth++
            elif ch == close
                depth--
                if depth == 0 doremi at + i
            ;
        ;
        return -1
    ;
    // Index of the bracket opening the one closing at `at`, -1 when unbalanced
    static fn matching_open string s, int at => int
        let close = s[at]
        let open = close == ')' ? '(' : (close == ']' ? '[' : '<')
        int depth = 0
        int i = at
        while i >= 0
            if s[i] == close do depth++
            elif s[i] == open
                depth--
                if depth == 0 doremi i
            ;
            i--
        ;
        return -1
    ;
    // Splits on `separator` outside of (), [] and <>
    static fn split_top string s, char separator => vector<string>
        vector<string> parts = {}
        int depth = 0
        let current = ""
        for i until s.size()
            let ch = s[i]
            if ch == '(' || ch == '[' || ch == '<' do depth++
            elif (ch == ')' || ch == ']' || ch == '>') && !(ch == '>' && i > 0 && (s[i - 1] == '-' || s[i - 1] == '=')) do depth--
            if ch == separator && depth <= 0
                parts.push_back(current)
                current = ""
                continue
            ;
            current += ch
        ;
        parts.push_back(current)
        return parts
    ;

    // Removes `static`/`pub`/`private`/`protected`/`virtual` in front of a declaration
    static fn strip_modifiers string t, bool *is_static, char *visibility => string
        loop
            let w = leading_word(t)
            if w == "static" do *is_static = true
            elif w == "pub" do *visibility = 'u'
            elif w == "private" do *visibility = 'r'
            elif w == "protected" do *visibility = 'o'
            elif w != "virtual" do break
            if t.size() == w.size() doremi ""
            t = trim(t.substr(w.size()))
        ;
        return t
    ;

    // `string` from `const string &`, `IContainer` from `IContainer *`, keeps generics
    static fn base_type string t => string
        t = trim(t)
        if starts_with_word(t, "const") do t = trim(t.substr(5))
        while t.size() > 0 && (t.back() == '*' || t.back() == '&' || t.back() == ' ') do t.pop_back()
        return t
    ;
    // `List` from `List<string>*`, `vector` from `std::vector<int>`
    static fn type_name string t => string
        t = base_type(t)
        let lt = t.find('<')
        let head = lt == string::npos ? t : t.substr(0, lt)
        let colons = head.rfind("::")
        if colons != string::npos do head = head.substr(colons + 2)
        return trim(head)
    ;
    // {"string", "int"} from `Dictionary<string, int>`
    static fn type_args string t => vector<string>
        vector<string> args = {}
        t = base_type(t)
        let lt = t.find('<')
        if lt == string::npos doremi args
        let gt = matching_close(t, lt)
        if gt < 0 doremi args
        foreach a in split_top(t.substr(lt + 1, gt - lt - 1), ',') do args.push_back(trim(a))
        return args
    ;
    // Replaces generic parameter names (whole words) with the given types
    static fn substitute string t, vector<string> params, vector<string> args => string
        if params.size() == 0 || args.size() == 0 doremi t
        let out = ""
        int i = 0
        int n = t.size()
        while i < n
            if !is_word_char(t[i])
                out += t[i]
                i++
                continue
            ;
            int start = i
            while i < n && is_word_char(t[i]) do i++
            let w = t.substr(start, i - start)
            let replaced = false
            for p until params.size()
                if params[p] == w && p < args.size()
                    out += args[p]
                    replaced = true
                    break
                ;
            ;
            if !replaced do out += w
        ;
        return out
    ;

    // `name args => ret` after `fn `. `=> bool do ...` keeps only `bool`
    static fn parse_fn string line, FnSignature *out => bool
        let t = strip_modifiers(trim(strip_comment(line)), &out->is_static, &out->visibility)
        if !starts_with_word(t, "fn") doremi false
        let rest = trim(t.substr(2))
        out->name = leading_word(rest)
        if !is_identifier(out->name) doremi false
        rest = rest.substr(out->name.size())
        if rest.size() > 0 && rest[0] == '<'
            let close = matching_close(rest, 0)
            if close < 0 doremi false
            out->generics = rest.substr(0, close + 1)
            rest = rest.substr(close + 1)
        ;
        let arrow = rest.find("=>")
        if arrow == string::npos
            out->args = trim(rest)
            return true
        ;
        out->args = trim(rest.substr(0, arrow))
        let ret = ""
        foreach w in split_top(trim(rest.substr(arrow + 2)), ' ')
            let lead = leading_word(w)
            if lead =|= "do" : "dore" : "dobr" : "doco" : "doremi" do break
            if w.size() == 0 do continue
            ret = ret.size() == 0 ? w : $"{ret} {w}"
        ;
        out->ret = ret
        return true
    ;
    static fn fn_detail FnSignature sig => string
        let detail = trim($"{sig.generics}{sig.args}")
        if sig.ret.size() > 0 do detail = detail.size() == 0 ? $"=> {sig.ret}" : $"{detail} => {sig.ret}"
        return detail
    ;

    // (name, type) pairs from `string text, Vector *pos, bool suggestions = true`
    static fn parse_params string args => vector<pair<string, string>>
        vector<pair<string, string>> params = {}
        foreach piece in split_top(args, ',')
            let declared = parse_declaration(piece)
            if declared.first.size() > 0 do params.push_back(declared)
        ;
        return params
    ;
    // (name, type) from `IContainer *_header = new IContainer()` / `int count`; empty name when it is not one
    static fn parse_declaration string text => pair<string, string>
        let none = make_pair((string)"", (string)"")
        let t = trim(strip_comment(text))
        if t.find("=>") != string::npos doremi none
        let eq = t.find('=')
        if eq != string::npos do t = trim(t.substr(0, eq))
        if t.size() == 0 || !is_word_char(t.back()) doremi none
        int name_start = t.size()
        while name_start > 0 && is_word_char(t[name_start - 1]) do name_start--
        let name = t.substr(name_start)
        let type = trim(t.substr(0, name_start))
        if !is_identifier(name) || type.size() == 0 doremi none
        if starts_with_word(type, "const") do type = trim(type.substr(5))
        if type.size() == 0 || !is_word_char(type[0]) || isdigit(type[0]) doremi none
        let first = leading_word(type)
        if is_keyword(first) && first != "const" doremi none
        // `a b c` is not a declaration, `List<string> x` and `Vector *pos` are
        let type_head = type_name(type)
        if !is_identifier(type_head) doremi none
        let after_head = trim(base_type(type).substr(min(base_type(type).size(), type_head.size())))
        if after_head.size() > 0 && after_head[0] != '<' && after_head[0] != ':' doremi none
        return make_pair(name, type)
    ;

    // `class Name<T> => Base` / `struct Name` / `enum Name`: fills name, kind, generics and bases
    static fn parse_class_header string line, ClassInfo *out => bool
        let t = trim(strip_comment(line))
        let keyword = leading_word(t)
        if keyword != "class" && keyword != "struct" && keyword != "enum" doremi false
        let rest = trim(t.substr(keyword.size()))
        let name = leading_word(rest)
        if !is_identifier(name) doremi false
        out->name = name
        out->kind = keyword[0]
        rest = trim(rest.substr(name.size()))
        if rest.size() > 0 && rest[0] == '<'
            let close = matching_close(rest, 0)
            if close < 0 doremi false
            foreach g in split_top(rest.substr(1, close - 1), ',') do out->generics.push_back(trim(g))
            rest = trim(rest.substr(close + 1))
        ;
        if rest.size() >= 2 && rest.compare(0, 2, "=>") == 0
            foreach b in split_top(trim(rest.substr(2)), ',')
                let base = trim(b)
                if base.size() > 0 do out->bases.push_back(base)
            ;
        ;
        return true
    ;

    // Files named by `extend => editor/[Move, Undo]` / `extend => a, b`, relative to `dir`
    static fn extended_files string line, string dir => vector<string>
        vector<string> files = {}
        let t = trim(strip_comment(line))
        if !starts_with_word(t, "extend") doremi files
        let arrow = t.find("=>")
        if arrow == string::npos doremi files
        let rest = trim(t.substr(arrow + 2))
        let prefix = ""
        let open = rest.find('[')
        if open != string::npos
            prefix = trim(rest.substr(0, open))
            let close = rest.find(']')
            rest = rest.substr(open + 1, close == string::npos ? string::npos : close - open - 1)
        ;
        foreach item in split_top(rest, ',')
            let name = trim(item)
            if name.size() > 0 do files.push_back($"{dir}/{prefix}{name}.ha")
        ;
        return files
    ;

    // One member line of a class body (already at the body's member indentation)
    static fn parse_member string line, ClassInfo *c, char section, vector<MemberInfo> *out =>
        let t = trim(strip_comment(line))
        if t.size() == 0 || t[0] == '>' || t[0] == ';' do return
        let first = leading_word(t)
        if first =|= "get" : "inc" : "use" : "extend" : "raw" : "compiler" do return
        if c->kind == 'e'
            foreach part in split_top(t, ',')
                let value = leading_word(trim(part))
                if is_identifier(value) do out->push_back(MemberInfo(value, 'e', c->name, c->name, true, 'u'))
            ;
            return
        ;
        let sig = FnSignature()
        if parse_fn(t, &sig)
            let visibility = sig.visibility == ' ' ? section : sig.visibility
            out->push_back(MemberInfo(sig.name, 'f', sig.ret, fn_detail(sig), sig.is_static, visibility))
            return
        ;
        let is_static = false
        let visibility = section
        let declaration = strip_modifiers(t, &is_static, &visibility)
        // Constructors / destructors
        if leading_word(declaration) == c->name || (declaration.size() > 0 && declaration[0] == '~') do return
        let field = parse_declaration(declaration)
        if field.first.size() == 0 do return
        out->push_back(MemberInfo(field.first, 'v', field.second, field.second, is_static, visibility))
    ;

    // The class whose header is lines[start], with its members.
    // `extend =>` files are read from disk when read_extended is set
    static fn parse_class vector<string> *lines, int start, string dir, bool read_extended => ClassInfo
        let c = ClassInfo()
        if !parse_class_header(lines->at(start), &c) doremi c
        int header_indent = indent_of(lines->at(start))
        int member_indent = -1
        char section = c.kind == 'c' ? 'r' : 'u'
        for k until lines->size() - start - 1
            let line = &lines->at(start + 1 + k)
            let t = trim(*line)
            if t.size() == 0 do continue
            int ind = indent_of(*line)
            if t =|= "pub" : "private" : "protected"
                section = t == "pub" ? 'u' : (t == "private" ? 'r' : 'o')
                continue
            ;
            if ind <= header_indent
                if t == ";" do break
                if !starts_with_word(t, "extend") && !starts_with_word(t, "pub") do break
            ;
            if member_indent < 0 do member_indent = ind
            if ind != member_indent do continue
            if starts_with_word(t, "extend")
                foreach f in extended_files(t, dir)
                    c.extended.push_back(f)
                    if !read_extended do continue
                    let extended_lines = readlines(f)
                    for e until extended_lines.size()
                        let el = &extended_lines.at(e)
                        if el->size() == 0 || indent_of(*el) != 0 do continue
                        parse_member(*el, &c, section, &c.members)
                    ;
                ;
                continue
            ;
            parse_member(*line, &c, section, &c.members)
        ;
        return c
    ;
    static fn is_class_header string line => bool
        int i = 0
        while i < line.size() && (line[i] == ' ' || line[i] == '\t') do i++
        let rest = line.substr(i, 7)
        return starts_with_word(rest, "class") || starts_with_word(rest, "struct") || starts_with_word(rest, "enum")
    ;
;
