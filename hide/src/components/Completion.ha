inc => unordered_map, unordered_set, ctime, thread, memory, atomic
get => Lgrep, CodeParse

// A word that can be suggested, with where it was defined (kind + signature) and
// how often it was seen.
// kind: 'f' fn, 'c' class, 's' struct, 'e' enum (or enum value), 'v' variable/field,
//       'k' keyword, 't' built-in type, ' ' plain word
struct CompletionWord
    string word = ""
    string detail = ""
    char kind = ' '
    int count = 0
    CompletionWord => do return
    CompletionWord string word, string detail, char kind =>
        this->word = word
        this->detail = detail
        this->kind = kind
    ;
;

struct CompletionMatch
    string word = ""
    string detail = ""
    char kind = ' '
    int score = 0
    CompletionMatch => do return
    CompletionMatch string word, string detail, char kind, int score =>
        this->word = word
        this->detail = detail
        this->kind = kind
        this->score = score
    ;
;

struct CompletionResult
    // The part of the word before the cursor that a match replaces
    string prefix = ""
    // Members of a resolved type (after `.`, `->` or `::`)
    bool is_member = false
    vector<CompletionMatch> matches = {}
    CompletionResult => do return
;

// An open editor's text, so other editors can complete from it
struct CompletionBuffer
    List<string> *text
    string *path
    CompletionBuffer => do return
    CompletionBuffer List<string> *text, string *path =>
        this->text = text
        this->path = path
    ;
;

// Word counts and definitions of one open buffer, updated line by line as it changes
struct BufferScan
    vector<string> lines = {}
    unordered_map<string, int> counts = {}
    vector<CompletionWord> definitions = {}
    BufferScan => do return
;

// Where something is defined, for go-to-definition. line is 1-based, owner is the class it is in
struct DefinitionSite
    string name = ""
    string file = ""
    string canonical = ""
    int line = 0
    string detail = ""
    char kind = ' '
    string owner = ""
    DefinitionSite => do return
    DefinitionSite string name, string file, int line, string detail, char kind, string owner =>
        this->name = name
        this->file = file
        this->line = line
        this->detail = detail
        this->kind = kind
        this->owner = owner
    ;
;

// What the background index knows about the project's files of one type
struct ProjectIndex
    unordered_map<string, CompletionWord> words = {}
    unordered_map<string, ClassInfo> classes = {}
    // fn name -> return type
    unordered_map<string, string> returns = {}
    // canonical path of a file pulled in with `extend =>` -> the class it belongs to
    unordered_map<string, string> extended_by = {}
    // name -> where it is defined (fns, classes, fields, enum values)
    unordered_map<string, vector<DefinitionSite>> sites = {}
    ProjectIndex => do return
;

// One step of `a.b(1)[0]->c`: separator before it, name, and what follows the name
struct ChainPart
    string separator = ""
    string name = ""
    string generic = ""
    string group = ""
    bool is_call = false
    int index_count = 0
    ChainPart => do return
;

fn completion_match_score_comparer CompletionMatch a, CompletionMatch b => bool doremi a.score > b.score
fn completion_match_comparer CompletionMatch a, CompletionMatch b => bool
    if a.score != b.score doremi a.score > b.score
    if a.word.size() != b.word.size() doremi a.word.size() < b.word.size()
    return a.word < b.word
;

class Completion
pub
    static vector<CompletionBuffer> buffers
    // Keyed by the buffer's address
    static unordered_map<uintptr_t, BufferScan> scans
    // Built in the background, rebuilt at most every index_seconds()
    static ProjectIndex project
    static string project_ext
    static long project_time
    static bool has_pending
    static string pending_ext
    // The index being built on a detached thread: quitting never waits for it
    static shared_ptr<ProjectIndex> pending_result
    static shared_ptr<atomic<bool>> pending_ready
    // Set when hide quits so a running build stops reading files
    static atomic<bool> stopping
    // The request being completed
    static vector<string> *ctx_lines
    static BufferScan *ctx_scan
    // Classes already looked up for this request
    static unordered_map<string, ClassInfo> class_memo
    static unordered_set<string> class_misses
    static string ctx_path
    static int ctx_y
    static string ctx_class
    static int resolve_depth
    static string canonical_cache_key
    static string canonical_cache_value

    static fn max_matches => int doremi 200
    static fn index_seconds => long doremi 30
    static fn max_index_files => int doremi 3000
    static fn nearby_lines => int doremi 40

    static fn is_word_char int ch => bool doremi CodeParse::is_word_char(ch)

    static fn add_buffer List<string> *text, string *path => do buffers.push_back(CompletionBuffer(text, path))
    static fn remove_buffer List<string> *text =>
        scans.erase((uintptr_t)text)
        for i until buffers.size()
            if buffers[i].text == text
                buffers.erase(buffers.begin() + i)
                return
            ;
        ;
    ;

    // Adds (sign 1) or removes (sign -1) every identifier of 2+ chars on the line
    static fn scan_line string line, unordered_map<string, int> *counts, int sign =>
        int i = 0
        int n = line.size()
        while i < n
            if !is_word_char(line[i]) doco i++
            int start = i
            while i < n && is_word_char(line[i]) do i++
            if isdigit(line[start]) do continue
            if i - start < 2 do continue
            let w = line.substr(start, i - start)
            if sign > 0
                (*counts)[w] += 1
                continue
            ;
            let it = counts->find(w)
            if it == counts->end() do continue
            it->second -= 1
            if it->second <= 0 do counts->erase(it)
        ;
    ;

    // A fn/class/struct/enum defined on the line, word is empty when there is none
    static fn line_definition string line => CompletionWord
        let sig = FnSignature()
        if CodeParse::parse_fn(line, &sig) doremi CompletionWord(sig.name, CodeParse::fn_detail(sig), 'f')
        if !CodeParse::is_class_header(line) doremi CompletionWord()
        let c = ClassInfo()
        if !CodeParse::parse_class_header(line, &c) doremi CompletionWord()
        string keyword = c.kind == 'c' ? "class" : (c.kind == 's' ? "struct" : "enum")
        string detail = keyword
        if c.generics.size() > 0
            let generics = ""
            foreach g in c.generics do generics = generics.size() == 0 ? g : $"{generics}, {g}"
            detail = $"{detail}<{generics}>"
        ;
        if c.bases.size() > 0
            let bases = ""
            foreach b in c.bases do bases = bases.size() == 0 ? b : $"{bases}, {b}"
            detail = $"{detail} => {bases}"
        ;
        return CompletionWord(c.name, detail, c.kind)
    ;

    // Rescans only the lines that changed since the last call (all of them when lines were added/removed)
    static fn scan_buffer List<string> *text, bool with_definitions => BufferScan*
        let scan = &scans[(uintptr_t)text]
        let lines = text->as_vec_ptr()
        if scan->lines.size() != lines->size()
            scan->lines = *lines
            scan->counts.clear()
            scan->definitions.clear()
            for i until lines->size()
                scan_line(lines->at(i), &scan->counts, 1)
                scan->definitions.push_back(with_definitions ? line_definition(lines->at(i)) : CompletionWord())
            ;
            return scan
        ;
        for i until lines->size()
            if scan->lines[i] == lines->at(i) do continue
            scan_line(scan->lines[i], &scan->counts, -1)
            scan_line(lines->at(i), &scan->counts, 1)
            scan->definitions[i] = with_definitions ? line_definition(lines->at(i)) : CompletionWord()
            scan->lines[i] = lines->at(i)
        ;
        return scan
    ;

    static fn add_definition unordered_map<string, CompletionWord> *words, CompletionWord found =>
        let it = words->find(found.word)
        if it == words->end()
            words->emplace(found.word, found)
            return
        ;
        if it->second.detail.size() == 0
            it->second.detail = found.detail
            it->second.kind = found.kind
        ;
    ;

    // Every fn, class/struct/enum, field and enum value defined in `lines`, with its line and class
    static fn collect_sites vector<string> *lines, string file, unordered_map<string, vector<DefinitionSite>> *out =>
        let current = ClassInfo()
        int class_indent = -1
        int member_indent = -1
        for i until lines->size()
            let line = &lines->at(i)
            let t = CodeParse::trim(*line)
            if t.size() == 0 do continue
            int ind = CodeParse::indent_of(*line)
            if current.name.size() > 0 && ind <= class_indent && t == ";"
                current = ClassInfo()
                continue
            ;
            if CodeParse::is_class_header(*line)
                let c = ClassInfo()
                if CodeParse::parse_class_header(*line, &c)
                    (*out)[c.name].push_back(DefinitionSite(c.name, file, i + 1, line_definition(*line).detail, c.kind, ""))
                    current = c
                    class_indent = ind
                    member_indent = -1
                    continue
                ;
            ;
            if t =|= "pub" : "private" : "protected" do continue
            // The first line of the class body sets the member indentation, whatever it declares
            let in_class = current.name.size() > 0 && ind > class_indent
            if in_class && member_indent < 0 do member_indent = ind
            let found = line_definition(*line)
            if found.word.size() > 0
                (*out)[found.word].push_back(DefinitionSite(found.word, file, i + 1, found.detail, 'f', current.name))
                continue
            ;
            if !in_class || ind != member_indent do continue
            vector<MemberInfo> members = {}
            CodeParse::parse_member(*line, &current, 'u', &members)
            foreach m in members do (*out)[m.name].push_back(DefinitionSite(m.name, file, i + 1, m.detail, m.kind, current.name))
        ;
    ;

    // Runs on a background thread: only touches its own locals
    static fn build_index string ext => ProjectIndex
        let result = ProjectIndex()
        vector<string> files = LGREP::lgrep()
        if ext == "ha"
            select lib from halppp_lib_dir()
                foreach f in LGREP::lgrep(lib, 0) do files.push_back($"{lib}/{f}")
            ;
        ;
        int file_count = 0
        foreach f in files
            if stopping.load() do break
            if CodeParse::extension(f) != ext do continue
            if file_count >= max_index_files() do break
            file_count++
            let lines = readlines(f)
            if ext == "ha" do collect_sites(&lines, f, &result.sites)
            unordered_map<string, int> counts = {}
            for i until lines.size()
                let line = &lines.at(i)
                scan_line(*line, &counts, 1)
                if ext != "ha" do continue
                let found = line_definition(*line)
                if found.word.size() == 0 do continue
                add_definition(&result.words, found)
                let sig = FnSignature()
                if CodeParse::parse_fn(*line, &sig)
                    if sig.ret.size() > 0 && result.returns.find(sig.name) == result.returns.end() do result.returns.emplace(sig.name, sig.ret)
                    continue
                ;
                let c = CodeParse::parse_class(&lines, i, CodeParse::directory_of(f), true)
                if c.name.size() == 0 do continue
                foreach e in c.extended do result.extended_by[CodeParse::canonical(e)] = c.name
                if result.classes.find(c.name) == result.classes.end() do result.classes.emplace(c.name, c)
            ;
            raw for (auto &kv : counts) { auto &entry = result.words[kv.first]; entry.word = kv.first; entry.count += kv.second; }
        ;
        // Canonical paths, and fns in `extend =>` files belong to the class that pulls them in
        unordered_map<string, string> canonical_paths = {}
        raw for (auto &kv : result.sites) for (auto &site : kv.second) { auto known = canonical_paths.find(site.file); if (known == canonical_paths.end()) known = canonical_paths.emplace(site.file, CodeParse::canonical(site.file)).first; site.canonical = known->second; if (site.owner.empty()) { auto owner = result.extended_by.find(site.canonical); if (owner != result.extended_by.end()) site.owner = owner->second; } }
        return result
    ;

    // Picks up a finished index and starts a new one when it is missing or stale
    static fn refresh string path =>
        let ext = CodeParse::extension(path)
        if ext == "" do return
        long now = time(0)
        if has_pending
            if !pending_ready->load() do return
            project = *pending_result
            pending_result = nullptr
            project_ext = pending_ext
            project_time = now
            has_pending = false
        ;
        if ext == project_ext && now - project_time < index_seconds() do return
        pending_ext = ext
        raw { auto result = std::make_shared<ProjectIndex>(); auto ready = std::make_shared<std::atomic<bool>>(false); pending_result = result; pending_ready = ready; std::thread([result, ready, ext]() { *result = Completion::build_index(ext); ready->store(true); }).detach(); }
        has_pending = true
    ;

    // Higher is better, -1 when the word does not match.
    // exact prefix 2000 > case-insensitive prefix 1500 > letters in order from the first one (<= 1000)
    static fn fuzzy_score string query, string word => int
        int qn = query.size()
        int wn = word.size()
        if qn == 0 doremi 2000
        if wn < qn doremi -1
        if word.compare(0, qn, query) == 0 doremi 2000
        let is_prefix = true
        for i until qn
            if tolower(query[i]) != tolower(word[i]) dobr is_prefix = false
        ;
        if is_prefix doremi 1500
        if tolower(query[0]) != tolower(word[0]) doremi -1
        int score = 0
        int qi = 0
        int last = -2
        for wi until wn
            if qi >= qn do break
            if tolower(word[wi]) != tolower(query[qi]) do continue
            let prev = wi == 0 ? '_' : word[wi - 1]
            let is_boundary = wi == 0 || prev == '_' || (isupper(word[wi]) && islower(prev))
            if is_boundary do score += 20
            elif last == wi - 1 do score += 10
            else do score += 1
            last = wi
            qi++
        ;
        if qi < qn doremi -1
        score -= wn - qn
        return clamp(500 + score, 0, 1000)
    ;

    static fn add_candidate unordered_map<string, CompletionMatch> *out, string prefix, string word, string detail, char kind, int bonus =>
        if word == prefix do return
        let it = out->find(word)
        if it != out->end()
            it->second.score += bonus
            if it->second.detail.size() == 0 && detail.size() > 0 do it->second.detail = detail
            if it->second.kind == ' ' do it->second.kind = kind
            return
        ;
        let score = fuzzy_score(prefix, word)
        if score < 0 do return
        out->emplace(word, CompletionMatch(word, detail, kind, score + bonus))
    ;

    // ---------- Types ----------

    static fn add_builtin ClassInfo *c, string name, string type, string detail =>
        c->members.push_back(MemberInfo(name, 'f', type, detail, false, 'u'))
    ;
    // The parts of std::string / std::vector / std::unordered_map used from halppp
    static fn builtin_class string name, ClassInfo *out => bool
        if name == "string" || name == "basic_string"
            out->name = "string"
            add_builtin(out, "size", "size_t", "=> size_t")
            add_builtin(out, "length", "size_t", "=> size_t")
            add_builtin(out, "substr", "string", "size_t pos, size_t len => string")
            add_builtin(out, "find", "size_t", "string s, size_t pos => size_t")
            add_builtin(out, "rfind", "size_t", "string s, size_t pos => size_t")
            add_builtin(out, "at", "char", "size_t i => char")
            add_builtin(out, "c_str", "const char*", "=> const char*")
            add_builtin(out, "empty", "bool", "=> bool")
            add_builtin(out, "clear", "", "")
            add_builtin(out, "append", "string", "string s => string&")
            add_builtin(out, "push_back", "", "char c")
            add_builtin(out, "pop_back", "", "")
            add_builtin(out, "insert", "string", "size_t pos, string s => string&")
            add_builtin(out, "erase", "string", "size_t pos, size_t len => string&")
            add_builtin(out, "replace", "string", "size_t pos, size_t len, string s => string&")
            add_builtin(out, "compare", "int", "string s => int")
            add_builtin(out, "front", "char", "=> char")
            add_builtin(out, "back", "char", "=> char")
            add_builtin(out, "begin", "", "=> iterator")
            add_builtin(out, "end", "", "=> iterator")
            return true
        ;
        if name == "vector"
            out->name = "vector"
            out->generics.push_back("T")
            add_builtin(out, "size", "size_t", "=> size_t")
            add_builtin(out, "push_back", "", "T value")
            add_builtin(out, "emplace_back", "", "T value")
            add_builtin(out, "pop_back", "", "")
            add_builtin(out, "at", "T", "size_t i => T")
            add_builtin(out, "front", "T", "=> T")
            add_builtin(out, "back", "T", "=> T")
            add_builtin(out, "empty", "bool", "=> bool")
            add_builtin(out, "clear", "", "")
            add_builtin(out, "erase", "", "iterator at")
            add_builtin(out, "insert", "", "iterator at, T value")
            add_builtin(out, "resize", "", "size_t n")
            add_builtin(out, "reserve", "", "size_t n")
            add_builtin(out, "data", "T*", "=> T*")
            add_builtin(out, "begin", "", "=> iterator")
            add_builtin(out, "end", "", "=> iterator")
            return true
        ;
        if name == "unordered_map" || name == "map"
            out->name = name
            out->generics.push_back("K")
            out->generics.push_back("V")
            add_builtin(out, "size", "size_t", "=> size_t")
            add_builtin(out, "find", "", "K key => iterator")
            add_builtin(out, "count", "size_t", "K key => size_t")
            add_builtin(out, "at", "V", "K key => V")
            add_builtin(out, "emplace", "", "K key, V value")
            add_builtin(out, "erase", "", "K key")
            add_builtin(out, "empty", "bool", "=> bool")
            add_builtin(out, "clear", "", "")
            add_builtin(out, "begin", "", "=> iterator")
            add_builtin(out, "end", "", "=> iterator")
            return true
        ;
        return false
    ;
    static fn is_builtin_type string w => bool
        if w =|= "int" : "bool" : "char" : "double" : "float" : "long" : "short" : "void" : "auto" : "string" : "size_t" : "vector" : "unordered_map" : "unsigned" doremi true
        return false
    ;

    // Finds the header through the buffer's scanned definitions instead of re-reading every line
    static fn parse_class_in vector<string> *lines, BufferScan *scan, string name, string path, ClassInfo *out => bool
        for i until scan->definitions.size()
            let d = &scan->definitions[i]
            if d->word != name || d->kind == 'f' || d->kind == ' ' do continue
            *out = CodeParse::parse_class(lines, i, CodeParse::directory_of(path), false)
            return true
        ;
        return false
    ;
    // A class from the open buffers (freshest) completed with what the index knows
    // (members from `extend =>` files), or a built-in one
    static fn find_class string name, ClassInfo *out => bool
        if name.size() == 0 || class_misses.count(name) > 0 doremi false
        let memo = class_memo.find(name)
        if memo != class_memo.end()
            *out = memo->second
            return true
        ;
        let found = find_class_impl(name, out)
        if found do class_memo[name] = *out
        else do class_misses.insert(name)
        return found
    ;
    static fn find_class_impl string name, ClassInfo *out => bool
        if builtin_class(name, out) doremi true
        let found = ctx_scan != nullptr && parse_class_in(ctx_lines, ctx_scan, name, ctx_path, out)
        if !found
            foreach b in buffers
                if b.text->as_vec_ptr() == ctx_lines do continue
                if CodeParse::extension(*b.path) != "ha" do continue
                if parse_class_in(b.text->as_vec_ptr(), scan_buffer(b.text, true), name, *b.path, out) dobr found = true
            ;
        ;
        let it = project.classes.find(name)
        if it == project.classes.end() doremi found
        if !found
            *out = it->second
            return true
        ;
        foreach m in it->second.members
            let exists = false
            foreach have in out->members
                if have.name == m.name dobr exists = true
            ;
            if !exists do out->members.push_back(m)
        ;
        return true
    ;
    // Members of `type` and its bases with generics filled in.
    // allow: 'r' every member, 'o' public and protected, 'u' public only
    static fn collect_members string type, bool want_static, char allow, int depth, vector<MemberInfo> *out =>
        if depth > 6 do return
        let c = ClassInfo()
        if !find_class(CodeParse::type_name(type), &c) do return
        let args = CodeParse::type_args(type)
        foreach m in c.members
            if want_static != (m.is_static || m.kind == 'e') do continue
            if allow == 'u' && m.visibility != 'u' do continue
            if allow == 'o' && m.visibility == 'r' do continue
            let exists = false
            foreach have in *out
                if have.name == m.name dobr exists = true
            ;
            if exists do continue
            m.type = CodeParse::substitute(m.type, c.generics, args)
            m.detail = CodeParse::substitute(m.detail, c.generics, args)
            out->push_back(m)
        ;
        foreach b in c.bases
            collect_members(CodeParse::substitute(b, c.generics, args), want_static, allow == 'r' ? 'o' : allow, depth + 1, out)
        ;
    ;
    static fn member_type string type, string name, bool want_static => string
        vector<MemberInfo> members = {}
        collect_members(type, want_static, 'r', 0, &members)
        foreach m in members
            if m.name == name doremi m.type
        ;
        return ""
    ;
    static fn derives string name, string base, int depth => bool
        if depth > 6 || name.size() == 0 doremi false
        if name == base doremi true
        let c = ClassInfo()
        if !find_class(name, &c) doremi false
        foreach b in c.bases
            if derives(CodeParse::type_name(b), base, depth + 1) doremi true
        ;
        return false
    ;
    // What indexing `type` gives: T of vector<T>/List<T>/..., V of maps, char of strings
    static fn element_type string type => string
        let name = CodeParse::type_name(type)
        let args = CodeParse::type_args(type)
        if name == "string" || name == "String" doremi "char"
        if (name == "unordered_map" || name == "map" || name == "Dictionary") && args.size() > 1 doremi args[1]
        if args.size() > 0 doremi args[0]
        let base = CodeParse::trim(type)
        if base.size() > 0 && base.back() == '*' doremi base.substr(0, base.size() - 1)
        return ""
    ;
    static fn apply_index string type, int count =>  string
        for i until count do type = element_type(type)
        return type
    ;

    // Splits `a.b(1)[0]->c::d` into parts, false when it is not such a chain
    static fn parse_chain string text, vector<ChainPart> *parts => bool
        int i = 0
        int n = text.size()
        let separator = ""
        while i < n
            let part = ChainPart()
            part.separator = separator
            if text[i] == '('
                int close = CodeParse::matching_close(text, i)
                if close < 0 doremi false
                part.group = text.substr(i + 1, close - i - 1)
                i = close + 1
            ;
            else
                int start = i
                while i < n && is_word_char(text[i]) do i++
                part.name = text.substr(start, i - start)
                if !CodeParse::is_identifier(part.name) doremi false
                if i < n && text[i] == '<'
                    int close = CodeParse::matching_close(text, i)
                    if close < 0 doremi false
                    part.generic = text.substr(i, close - i + 1)
                    i = close + 1
                ;
            ;
            while i < n && (text[i] == '(' || text[i] == '[')
                let is_call = text[i] == '('
                int close = CodeParse::matching_close(text, i)
                if close < 0 doremi false
                if is_call do part.is_call = true
                else do part.index_count++
                i = close + 1
            ;
            parts->push_back(part)
            if i >= n do break
            if text[i] == '.'
                separator = "."
                i++
            ;
            elif i + 1 < n && text[i] == '-' && text[i + 1] == '>'
                separator = "->"
                i += 2
            ;
            elif i + 1 < n && text[i] == ':' && text[i + 1] == ':'
                separator = "::"
                i += 2
            ;
            else doremi false
        ;
        return parts->size() > 0
    ;
    // The `a.b(1)->c` right before position `end`
    static fn chain_before string line, int end => string
        let s = line.substr(0, end)
        int i = s.size()
        loop
            let consumed = false
            while i > 0 && (s[i - 1] == ')' || s[i - 1] == ']')
                int open = CodeParse::matching_open(s, i - 1)
                if open < 0 doremi ""
                i = open
                consumed = true
            ;
            if i > 0 && s[i - 1] == '>' && !(i > 1 && s[i - 2] == '-')
                int open = CodeParse::matching_open(s, i - 1)
                if open < 0 doremi ""
                i = open
            ;
            int word_end = i
            while i > 0 && is_word_char(s[i - 1]) do i--
            if i == word_end && !consumed do break
            if i >= 1 && s[i - 1] == '.' && !(i >= 2 && s[i - 2] == '.')
                i -= 1
                continue
            ;
            if i >= 2 && ((s[i - 2] == '-' && s[i - 1] == '>') || (s[i - 2] == ':' && s[i - 1] == ':'))
                i -= 2
                continue
            ;
            break
        ;
        return s.substr(i)
    ;

    // Type of a chain like `_content->Offset().x`
    static fn chain_type string text => string
        vector<ChainPart> parts = {}
        if !parse_chain(text, &parts) doremi ""
        let first = parts[0]
        let type = ""
        int i = 1
        if first.name.size() == 0 do type = expr_type(first.group)
        elif first.name == "this" do type = ctx_class.size() > 0 ? $"{ctx_class}*" : ""
        elif parts.size() > 1 && parts[1].separator == "::"
            let c = ClassInfo()
            if !find_class(first.name, &c) doremi ""
            if c.kind == 'e' doremi first.name
            type = apply_index(member_type($"{first.name}{first.generic}", parts[1].name, true), parts[1].index_count)
            i = 2
        ;
        elif first.is_call
            let c = ClassInfo()
            if find_class(first.name, &c) do type = $"{first.name}{first.generic}"
            else do type = call_type(first.name)
        ;
        else do type = var_type(first.name)
        type = apply_index(type, first.index_count)
        while i < parts.size()
            if type.size() == 0 doremi ""
            type = member_type(type, parts[i].name, parts[i].separator == "::")
            type = apply_index(type, parts[i].index_count)
            i++
        ;
        return type
    ;
    // Return type of `name(...)` called without a receiver
    static fn call_type string name => string
        if ctx_class.size() > 0
            let t = member_type(ctx_class, name, false)
            if t.size() > 0 doremi t
            t = member_type(ctx_class, name, true)
            if t.size() > 0 doremi t
        ;
        if ctx_lines != nullptr
            foreach line in *ctx_lines
                if line.find(name) == string::npos do continue
                let sig = FnSignature()
                if CodeParse::parse_fn(line, &sig) && sig.name == name doremi sig.ret
            ;
        ;
        let r = project.returns.find(name)
        return r == project.returns.end() ? "" : r->second
    ;

    // Type of an expression on the right of `let x =`
    static fn expr_type string text => string
        if resolve_depth > 8 doremi ""
        resolve_depth++
        let t = expr_type_impl(text)
        resolve_depth--
        return t
    ;
    static fn expr_type_impl string text => string
        let e = CodeParse::trim(CodeParse::strip_comment(text))
        if e.size() == 0 doremi ""
        if e[0] == '"' || (e.size() > 1 && (e[0] == '$' || e[0] == 'R') && e[1] == '"') doremi "string"
        if e[0] == '\'' doremi "char"
        if isdigit(e[0]) || (e[0] == '-' && e.size() > 1 && isdigit(e[1])) doremi e.find('.') == string::npos ? "int" : "double"
        if e == "true" || e == "false" || e[0] == '!' doremi "bool"
        let ternary = CodeParse::split_top(e, '?')
        if ternary.size() > 1 doremi expr_type(CodeParse::split_top(ternary[1], ':')[0])
        if CodeParse::starts_with_word(e, "new")
            let rest = CodeParse::trim(e.substr(3))
            let name = CodeParse::leading_word(rest)
            rest = rest.substr(name.size())
            let generic = ""
            if rest.size() > 0 && rest[0] == '<'
                int close = CodeParse::matching_close(rest, 0)
                if close > 0 do generic = rest.substr(0, close + 1)
            ;
            return $"{name}{generic}*"
        ;
        if e[0] == '&'
            let t = expr_type(e.substr(1))
            return t.size() == 0 ? "" : $"{t}*"
        ;
        if e[0] == '*'
            let t = CodeParse::trim(expr_type(e.substr(1)))
            if t.size() > 0 && t.back() == '*' do t.pop_back()
            return t
        ;
        if e[0] == '('
            int close = CodeParse::matching_close(e, 0)
            if close < 0 doremi ""
            let inner = CodeParse::trim(e.substr(1, close - 1))
            let after = CodeParse::trim(e.substr(close + 1))
            if after.size() == 0 doremi expr_type(inner)
            // `(Type*)value` is a cast
            if CodeParse::is_identifier(CodeParse::type_name(inner)) && inner.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_*&<>:, ") == string::npos doremi inner
        ;
        if CodeParse::starts_with_word(e, "Some") && e.size() > 4 && e[4] == '('
            int close = CodeParse::matching_close(e, 4)
            if close < 0 doremi ""
            let t = expr_type(e.substr(5, close - 5))
            return t.size() == 0 ? "" : $"Option<{t}>"
        ;
        if CodeParse::starts_with_word(e, "None") && e.size() > 4 && e[4] == '<'
            int close = CodeParse::matching_close(e, 4)
            if close < 0 doremi ""
            return $"Option{e.substr(4, close - 3)}"
        ;
        return chain_type(e)
    ;

    // Type of `name` when the line declares it: (declared, type)
    static fn declared_on_line string line, string name => pair<bool, string>
        let none = make_pair(false, (string)"")
        if line.find(name) == string::npos doremi none
        let t = CodeParse::trim(CodeParse::strip_comment(line))
        if CodeParse::starts_with_word(t, "let")
            let rest = CodeParse::trim(t.substr(3))
            if CodeParse::leading_word(rest) != name doremi none
            let after = CodeParse::trim(rest.substr(name.size()))
            if after.size() == 0 || after[0] != '=' doremi none
            return make_pair(true, expr_type(after.substr(1)))
        ;
        if CodeParse::starts_with_word(t, "for")
            let rest = CodeParse::trim(t.substr(3))
            if CodeParse::leading_word(rest) == name doremi make_pair(true, (string)"int")
            return none
        ;
        if CodeParse::starts_with_word(t, "foreach")
            let rest = t.substr(7)
            let at = rest.find(" in ")
            if at == string::npos doremi none
            let names = CodeParse::split_top(rest.substr(0, at), ',')
            for k until names.size()
                if CodeParse::trim(names[k]) != name do continue
                if names.size() > 1 && k == 0 doremi make_pair(true, (string)"int")
                return make_pair(true, element_type(expr_type(rest.substr(at + 4))))
            ;
            return none
        ;
        if CodeParse::starts_with_word(t, "select")
            let rest = CodeParse::trim(t.substr(6))
            if CodeParse::leading_word(rest) != name doremi none
            let at = rest.find(" from ")
            if at == string::npos doremi none
            return make_pair(true, element_type(expr_type(rest.substr(at + 6))))
        ;
        let params = ""
        let sig = FnSignature()
        if CodeParse::parse_fn(t, &sig) do params = sig.args
        elif t.size() > 0 && t[0] == '>'
            // local lambda: `> name captures (Type a, Type b)`
            let open = t.find('(')
            let close = t.rfind(')')
            if open != string::npos && close != string::npos && close > open do params = t.substr(open + 1, close - open - 1)
        ;
        elif ctx_class.size() > 0 && CodeParse::leading_word(t) == ctx_class && t.find("=>") != string::npos
            // constructor
            params = t.substr(ctx_class.size(), t.find("=>") - ctx_class.size())
        ;
        if params.size() > 0
            foreach p in CodeParse::parse_params(params)
                if p.first == name doremi make_pair(true, p.second)
            ;
            return none
        ;
        let declared = CodeParse::parse_declaration(t)
        if declared.first == name doremi make_pair(true, declared.second)
        return none
    ;
    // Line of the fn (or constructor) the line `y` is in, -1 outside of one
    static fn function_start int y => int
        let cur = ctx_lines->at(y)
        int cur_indent = CodeParse::indent_of(cur)
        if CodeParse::trim(cur).size() == 0 do cur_indent = 1000
        for k until y
            let line = &ctx_lines->at(y - 1 - k)
            let t = CodeParse::trim(*line)
            if t.size() == 0 do continue
            int ind = CodeParse::indent_of(*line)
            if ind >= cur_indent do continue
            let sig = FnSignature()
            if CodeParse::parse_fn(t, &sig) doremi y - 1 - k
            if ctx_class.size() > 0 && CodeParse::leading_word(t) == ctx_class && t.find("=>") != string::npos doremi y - 1 - k
            if CodeParse::is_class_header(*line) doremi -1
            cur_indent = ind
        ;
        return -1
    ;
    static fn var_type string name => string
        int start = function_start(ctx_y)
        // The current fn first, then the enclosing class's fields, then anything above
        for k until ctx_y
            int y = ctx_y - 1 - k
            if start >= 0 && y < start do break
            let found = declared_on_line(ctx_lines->at(y), name)
            if found.first doremi found.second
        ;
        if ctx_class.size() > 0
            let t = member_type(ctx_class, name, false)
            if t.size() > 0 doremi t
            t = member_type(ctx_class, name, true)
            if t.size() > 0 doremi t
        ;
        if start < 0 doremi ""
        for k until start
            let found = declared_on_line(ctx_lines->at(start - 1 - k), name)
            if found.first doremi found.second
        ;
        return ""
    ;
    // Class the cursor is in: the class around it, or the class that `extend =>`s this file
    static fn enclosing_class int y => string
        for k until y + 1
            let line = &ctx_lines->at(y - k)
            if line->size() == 0 || CodeParse::indent_of(*line) != 0 do continue
            let t = CodeParse::trim(*line)
            if t.size() == 0 do continue
            if t =|= "pub" : "private" : "protected" do continue
            if t.size() >= 2 && t[0] == '/' && t[1] == '/' do continue
            if t == ";" do break
            if CodeParse::is_class_header(t)
                let c = ClassInfo()
                if CodeParse::parse_class_header(t, &c) doremi c.name
            ;
            if CodeParse::starts_with_word(t, "fn") || CodeParse::starts_with_word(t, "private") || CodeParse::starts_with_word(t, "static") || CodeParse::starts_with_word(t, "pub") do break
        ;
        if canonical_cache_key != ctx_path
            canonical_cache_key = ctx_path
            canonical_cache_value = CodeParse::canonical(ctx_path)
        ;
        let it = project.extended_by.find(canonical_cache_value)
        return it == project.extended_by.end() ? "" : it->second
    ;

    // ---------- Matching ----------

    // `.`, `->` or `::` right before position `start`, "" when there is none
    static fn member_operator string line, int start => string
        if start >= 1 && line[start - 1] == '.' doremi "."
        if start >= 2 && line[start - 2] == '-' && line[start - 1] == '>' doremi "->"
        if start >= 2 && line[start - 2] == ':' && line[start - 1] == ':' doremi "::"
        return ""
    ;
    // Members after `receiver` + `op`; false when the receiver's type is unknown
    static fn member_matches string receiver, string op, string prefix, vector<CompletionMatch> *out => bool
        vector<MemberInfo> members = {}
        if op == "::"
            let name = CodeParse::type_name(receiver)
            let c = ClassInfo()
            if !CodeParse::is_identifier(name) || !find_class(name, &c) doremi false
            collect_members(receiver, true, name == ctx_class ? 'r' : 'u', 0, &members)
        ;
        else
            let type = chain_type(receiver)
            if type.size() == 0 doremi false
            let name = CodeParse::type_name(type)
            let allow = name == ctx_class ? 'r' : (derives(ctx_class, name, 0) ? 'o' : 'u')
            collect_members(type, false, allow, 0, &members)
        ;
        if members.size() == 0 doremi false
        foreach i, m in members
            int score = fuzzy_score(prefix, m.name)
            if score < 0 do continue
            // Keep declaration order among equally good matches
            out->push_back(CompletionMatch(m.name, m.detail, m.kind, score - min(i, 400)))
        ;
        stable_sort(out->begin(), out->end(), &completion_match_score_comparer)
        if out->size() > max_matches() do out->resize(max_matches())
        return true
    ;

    // Where a type name is expected: after `new`, as a fn's return type, a base class or a generic argument
    static fn is_type_position string line, int start => bool
        let before = CodeParse::trim(line.substr(0, start))
        if before.size() == 0 doremi false
        let t = CodeParse::trim(line)
        if before.back() == '<'
            // `List<` but not `count<`
            int end = before.size() - 1
            int begin = end
            while begin > 0 && is_word_char(before[begin - 1]) do begin--
            let name = before.substr(begin, end - begin)
            let c = ClassInfo()
            return name.size() > 0 && (is_builtin_type(name) || find_class(name, &c))
        ;
        if before.size() >= 3 && before.compare(before.size() - 3, 3, "new") == 0
            return before.size() == 3 || !is_word_char(before[before.size() - 4])
        ;
        if before.size() >= 2 && before.compare(before.size() - 2, 2, "=>") == 0
            let is_static = false
            let visibility = ' '
            let decl = CodeParse::strip_modifiers(t, &is_static, &visibility)
            if CodeParse::starts_with_word(decl, "fn") || CodeParse::is_class_header(decl) doremi before.find("=>") == before.size() - 2
        ;
        return false
    ;

    // Names declared in the fn around the cursor (params, let, for, foreach, select, typed declarations)
    static fn local_names int start => vector<string>
        vector<string> names = {}
        if start < 0 doremi names
        let sig = FnSignature()
        let header = ctx_lines->at(start)
        let params = ""
        if CodeParse::parse_fn(header, &sig) do params = sig.args
        elif ctx_class.size() > 0 && header.find("=>") != string::npos
            let t = CodeParse::trim(header)
            params = t.substr(min(t.size(), ctx_class.size()), t.find("=>") - min(t.size(), ctx_class.size()))
        ;
        foreach p in CodeParse::parse_params(params) do names.push_back(p.first)
        for y until ctx_y - start - 1
            let t = CodeParse::trim(CodeParse::strip_comment(ctx_lines->at(start + 1 + y)))
            if t.size() == 0 do continue
            let first = CodeParse::leading_word(t)
            if first =|= "let" : "for" : "select"
                let name = CodeParse::leading_word(CodeParse::trim(t.substr(first.size())))
                if CodeParse::is_identifier(name) do names.push_back(name)
                continue
            ;
            if first == "foreach"
                let at = t.find(" in ")
                if at == string::npos do continue
                foreach n in CodeParse::split_top(t.substr(7, at - 7), ',')
                    let name = CodeParse::trim(n)
                    if CodeParse::is_identifier(name) do names.push_back(name)
                ;
                continue
            ;
            let declared = CodeParse::parse_declaration(t)
            if declared.first.size() > 0 do names.push_back(declared.first)
        ;
        return names
    ;

    // Ranked words for `prefix`. Within each match tier (exact prefix > any-case prefix > in order):
    // variables of the current fn > members of the current class > words near the cursor >
    // words of the current file > other open files > the rest of the project
    static fn word_matches List<string> *current, string prefix, string typed_word, int start, vector<string> keywords => vector<CompletionMatch>
        let ext = CodeParse::extension(ctx_path)
        let with_definitions = ext == "ha"
        let line = ctx_lines->at(ctx_y)
        let types_only = with_definitions && is_type_position(line, start)
        let starts_statement = CodeParse::trim(line.substr(0, start)).size() == 0
        unordered_map<string, CompletionMatch> found = {}

        if with_definitions && !types_only
            int fn_start = function_start(ctx_y)
            foreach name in local_names(fn_start)
                if name == typed_word || fuzzy_score(prefix, name) < 0 do continue
                add_candidate(&found, prefix, name, var_type(name), 'v', 120)
            ;
            if ctx_class.size() > 0
                vector<MemberInfo> members = {}
                collect_members(ctx_class, false, 'r', 0, &members)
                collect_members(ctx_class, true, 'r', 0, &members)
                foreach m in members do add_candidate(&found, prefix, m.name, m.detail, m.kind, 70)
            ;
        ;

        unordered_map<string, int> nearby = {}
        int from_y = max(0, ctx_y - nearby_lines())
        int to_y = min((int)ctx_lines->size(), ctx_y + nearby_lines() + 1)
        for y until to_y - from_y do scan_line(ctx_lines->at(from_y + y), &nearby, 1)

        let scan = ctx_scan
        foreach d in scan->definitions
            if d.word.size() > 0 do add_candidate(&found, prefix, d.word, d.detail, d.kind, 10)
        ;
        raw for (auto &kv : scan->counts) { int count = kv.second - (kv.first == typed_word ? 1 : 0); if (count <= 0) continue; int near = nearby.count(kv.first) && (kv.first != typed_word || nearby[kv.first] > 1) ? 40 : 0; add_candidate(&found, prefix, kv.first, "", ' ', 20 + std::min(count, 20) + near); }
        foreach b in buffers
            if b.text == current do continue
            if CodeParse::extension(*b.path) != ext do continue
            let other = scan_buffer(b.text, with_definitions)
            foreach d in other->definitions
                if d.word.size() > 0 do add_candidate(&found, prefix, d.word, d.detail, d.kind, 5)
            ;
            raw for (auto &kv : other->counts) add_candidate(&found, prefix, kv.first, "", ' ', 10 + std::min(kv.second, 10));
        ;
        if project_ext == ext
            // Iterated in place: the index can hold tens of thousands of words
            raw for (auto &kv : project.words) add_candidate(&found, prefix, kv.first, kv.second.detail, kv.second.kind, std::min(kv.second.count, 10) / 2 + (kv.second.detail.size() > 0 ? 3 : 0));
        ;
        foreach k in keywords do add_candidate(&found, prefix, k, "", 'k', starts_statement ? 60 : 0)

        vector<CompletionMatch> result = {}
        raw for (auto &kv : found) { if (types_only && !(kv.second.kind == 'c' || kv.second.kind == 's' || (kv.second.kind == 'e' && kv.second.detail.rfind("enum", 0) == 0) || is_builtin_type(kv.first) || project.classes.count(kv.first))) continue; result.push_back(kv.second); }
        if types_only
            raw for (auto w : {"int", "bool", "char", "double", "float", "long", "short", "void", "auto", "string", "size_t", "vector", "unordered_map"}) { if (found.count(w)) continue; int score = fuzzy_score(prefix, w); if (score >= 0 && prefix != w) result.push_back(CompletionMatch(w, "", 't', score)); }
        ;
        sort(result.begin(), result.end(), &completion_match_comparer)
        if result.size() > max_matches() do result.resize(max_matches())
        return result
    ;

    static fn set_context List<string> *text, string path, int cy =>
        let is_halppp = CodeParse::extension(path) == "ha"
        ctx_lines = text->as_vec_ptr()
        ctx_scan = scan_buffer(text, is_halppp)
        ctx_path = path
        ctx_y = cy
        resolve_depth = 0
        class_memo.clear()
        class_misses.clear()
        ctx_class = is_halppp ? enclosing_class(cy) : ""
    ;
    static fn site_owned_by DefinitionSite site, string owner => bool
        return site.owner.size() > 0 && (site.owner == owner || derives(owner, site.owner, 0))
    ;
    // Where the word at line `cy`, column `cx` is defined, best guess first:
    // a local variable's declaration, a member of the receiver's type (after `.`, `->`, `::`),
    // members of the current class, then everything else with that name.
    // Open buffers are read as they are now, the rest of the project from the index
    static fn definitions List<string> *text, string path, int cy, int cx => vector<DefinitionSite>
        vector<DefinitionSite> result = {}
        refresh(path)
        if cy >= text->size() || CodeParse::extension(path) != "ha" doremi result
        set_context(text, path, cy)
        let line = text->at(cy)
        int start = min((int)line.size(), cx)
        while start > 0 && is_word_char(line[start - 1]) do start--
        int end = start
        while end < line.size() && is_word_char(line[end]) do end++
        let word = line.substr(start, end - start)
        if !CodeParse::is_identifier(word) doremi result

        let op = member_operator(line, start)
        if op.size() == 0
            int fn_start = function_start(cy)
            for k until cy - max(fn_start, 0)
                int y = cy - 1 - k
                if fn_start >= 0 && y < fn_start do break
                if declared_on_line(ctx_lines->at(y), word).first
                    result.push_back(DefinitionSite(word, path, y + 1, "local", 'v', ""))
                    return result
                ;
            ;
        ;

        vector<DefinitionSite> found = {}
        unordered_set<string> open_files = {}
        // The current text first (it may not be registered), then the other open buffers
        vector<CompletionBuffer> sources = {CompletionBuffer(text, &path)}
        foreach b in buffers do sources.push_back(b)
        foreach b in sources
            if CodeParse::extension(*b.path) != "ha" do continue
            let canonical = CodeParse::canonical(*b.path)
            if open_files.count(canonical) > 0 do continue
            open_files.insert(canonical)
            unordered_map<string, vector<DefinitionSite>> sites = {}
            collect_sites(b.text->as_vec_ptr(), *b.path, &sites)
            let by_name = sites.find(word)
            if by_name == sites.end() do continue
            foreach site in by_name->second
                site.canonical = canonical
                if site.owner.size() == 0
                    let owner = project.extended_by.find(canonical)
                    if owner != project.extended_by.end() do site.owner = owner->second
                ;
                found.push_back(site)
            ;
        ;
        if project_ext == "ha"
            let by_name = project.sites.find(word)
            if by_name != project.sites.end()
                foreach site in by_name->second
                    if open_files.count(site.canonical) == 0 do found.push_back(site)
                ;
            ;
        ;

        let owner = ""
        if op == "::" do owner = CodeParse::type_name(chain_before(line, start - 2))
        elif op.size() > 0 do owner = CodeParse::type_name(chain_type(chain_before(line, start - op.size())))
        if owner.size() > 0
            foreach site in found
                if site_owned_by(site, owner) do result.push_back(site)
            ;
            if result.size() > 0 doremi result
        ;
        // A receiver whose type is unknown could be anything: offer every match
        if op.size() > 0 doremi found
        if ctx_class.size() > 0
            foreach site in found
                if site_owned_by(site, ctx_class) do result.push_back(site)
            ;
            if result.size() > 0 doremi result
        ;
        return found
    ;

    // Suggestions at line `cy`, column `cx` of `text` (the editor showing `path`)
    static fn complete List<string> *text, string path, int cy, int cx, vector<string> keywords => CompletionResult
        let result = CompletionResult()
        refresh(path)
        if cy >= text->size() doremi result
        let is_halppp = CodeParse::extension(path) == "ha"
        ctx_lines = text->as_vec_ptr()
        ctx_scan = scan_buffer(text, is_halppp)
        ctx_path = path
        ctx_y = cy
        resolve_depth = 0
        class_memo.clear()
        class_misses.clear()
        let line = text->at(cy)
        int end = min((int)line.size(), cx)
        int start = end
        while start > 0 && is_word_char(line[start - 1]) do start--
        if start < end && isdigit(line[start]) doremi result
        result.prefix = line.substr(start, end - start)
        int after = end
        while after < line.size() && is_word_char(line[after]) do after++
        let typed_word = line.substr(start, after - start)
        ctx_class = is_halppp ? enclosing_class(cy) : ""

        let op = is_halppp ? member_operator(line, start) : ""
        if op.size() > 0
            let receiver = chain_before(line, start - op.size())
            if receiver.size() > 0 && member_matches(receiver, op, result.prefix, &result.matches)
                result.is_member = true
                return result
            ;
        ;
        if result.prefix.size() == 0 doremi result
        result.matches = word_matches(text, result.prefix, typed_word, start, keywords)
        return result
    ;
;
