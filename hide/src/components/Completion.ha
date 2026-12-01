inc => unordered_map, future, ctime
get => Lgrep

// A word that can be suggested, with where it was defined (kind + signature) and
// how often it was seen.
// kind: 'f' fn, 'c' class, 's' struct, 'e' enum, 'k' keyword, ' ' plain word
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

// halppp's foreach indexes its container, so maps are copied out to a vector first
fn map_entries<T> unordered_map<string, T> *m => vector<pair<string, T>>
    vector<pair<string, T>> entries = {}
    entries.reserve(m->size())
    raw for (auto &entry : *m) entries.push_back(entry);
    return entries
;

fn completion_match_comparer CompletionMatch a, CompletionMatch b => bool
    if a.score != b.score doremi a.score > b.score
    if a.word.size() != b.word.size() doremi a.word.size() < b.word.size()
    return a.word < b.word
;

class Completion
pub
    static vector<CompletionBuffer> buffers
    // Words and definitions from the project's files (and the halppp library for .ha),
    // built in the background and rebuilt at most every INDEX_SECONDS
    static unordered_map<string, CompletionWord> index
    static string index_ext
    static long index_time
    static bool has_pending
    static string pending_ext
    static future<unordered_map<string, CompletionWord>> pending

    static fn max_matches => int doremi 200
    static fn index_seconds => long doremi 30
    static fn max_index_files => int doremi 3000

    static fn is_word_char int ch => bool doremi ch == '_' || (ch > 0 && ch < 128 && isalnum(ch))
    static fn trim string s => string
        int start = 0
        int end = s.size()
        while start < end && (s[start] == ' ' || s[start] == '\t') do start++
        while end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r') do end--
        return s.substr(start, end - start)
    ;
    static fn extension string path => string
        let dot = path.rfind('.')
        if dot == string::npos doremi ""
        let slash = path.rfind('/')
        if slash != string::npos && slash > dot doremi ""
        return path.substr(dot + 1)
    ;
    static fn leading_word string s => string
        int end = 0
        while end < s.size() && is_word_char(s[end]) do end++
        return s.substr(0, end)
    ;

    static fn add_buffer List<string> *text, string *path => do buffers.push_back(CompletionBuffer(text, path))
    static fn remove_buffer List<string> *text =>
        for i until buffers.size()
            if buffers[i].text == text
                buffers.erase(buffers.begin() + i)
                return
            ;
        ;
    ;

    // Counts every identifier (2+ chars, not starting with a digit) on the line
    static fn scan_line string line, unordered_map<string, int> *counts =>
        int i = 0
        int n = line.size()
        while i < n
            if !is_word_char(line[i]) doco i++
            int start = i
            while i < n && is_word_char(line[i]) do i++
            if isdigit(line[start]) do continue
            if i - start < 2 do continue
            (*counts)[line.substr(start, i - start)] += 1
        ;
    ;

    // Reads a halppp definition (fn/class/struct/enum) from a line
    static fn parse_definition string raw_line, CompletionWord *out => bool
        let line = trim(raw_line)
        loop
            let modifier = leading_word(line)
            if modifier != "static" && modifier != "pub" && modifier != "private" && modifier != "virtual" do break
            line = trim(line.substr(modifier.size()))
        ;
        let keyword = leading_word(line)
        if keyword != "fn" && keyword != "class" && keyword != "struct" && keyword != "enum" doremi false
        if line.size() <= keyword.size() || line[keyword.size()] != ' ' doremi false
        let rest = trim(line.substr(keyword.size()))
        let name = leading_word(rest)
        if name.size() == 0 || isdigit(name[0]) doremi false
        rest = rest.substr(name.size())
        let generics = ""
        if rest.size() > 0 && rest[0] == '<'
            let close = rest.find('>')
            if close == string::npos doremi false
            generics = rest.substr(0, close + 1)
            rest = rest.substr(close + 1)
        ;
        out->word = name
        if keyword != "fn"
            out->kind = keyword[0]
            let tail = trim(rest)
            out->detail = tail.size() == 0 ? $"{keyword}{generics}" : $"{keyword}{generics} {tail}"
            return true
        ;
        out->kind = 'f'
        let args = ""
        let ret = ""
        let arrow = rest.find("=>")
        if arrow == string::npos do args = trim(rest)
        else
            args = trim(rest.substr(0, arrow))
            ret = trim(rest.substr(arrow + 2))
        ;
        // `=> bool do ...` / `=> doremi x`: keep only the return type
        let words = String(ret).split(' ')
        ret = ""
        foreach w in words
            let lead = leading_word(w)
            if lead == "do" || lead == "dore" || lead == "dobr" || lead == "doco" || lead == "doremi" do break
            ret = ret.size() == 0 ? w : $"{ret} {w}"
        ;
        let detail = $"{generics}{args}"
        if ret.size() > 0 do detail = detail.size() == 0 ? $"=> {ret}" : $"{detail} => {ret}"
        out->detail = trim(detail)
        return true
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
    static fn scan_lines vector<string> *lines, bool with_definitions, unordered_map<string, int> *counts, unordered_map<string, CompletionWord> *definitions =>
        foreach line in *lines
            scan_line(line, counts)
            if !with_definitions do continue
            let parsed = CompletionWord()
            if parse_definition(line, &parsed) do add_definition(definitions, parsed)
        ;
    ;

    // Runs on a background thread: only touches its own locals
    static fn build_index string ext => unordered_map<string, CompletionWord>
        unordered_map<string, CompletionWord> result = {}
        vector<string> files = LGREP::lgrep()
        if ext == "ha"
            select lib from halppp_lib_dir()
                foreach f in LGREP::lgrep(lib, 0) do files.push_back($"{lib}/{f}")
            ;
        ;
        int file_count = 0
        foreach f in files
            if extension(f) != ext do continue
            if file_count >= max_index_files() do break
            file_count++
            let lines = readlines(f)
            unordered_map<string, int> counts = {}
            scan_lines(&lines, ext == "ha", &counts, &result)
            foreach kv in map_entries(&counts)
                let entry = &result[kv.first]
                entry->word = kv.first
                entry->count += kv.second
            ;
        ;
        return result
    ;

    // Picks up a finished index and starts a new one when it is missing or stale
    static fn refresh string path =>
        let ext = extension(path)
        if ext == "" do return
        long now = time(0)
        if has_pending
            if pending.wait_for(chrono::seconds(0)) != future_status::ready do return
            index = pending.get()
            index_ext = pending_ext
            index_time = now
            has_pending = false
        ;
        if ext == index_ext && now - index_time < index_seconds() do return
        pending_ext = ext
        pending = async(launch::async, Completion::build_index, ext)
        has_pending = true
    ;

    // Higher is better, -1 when the word does not match.
    // exact prefix > case-insensitive prefix > fuzzy (letters in order, first letter must match)
    static fn fuzzy_score string query, string word => int
        int qn = query.size()
        int wn = word.size()
        if qn == 0 || wn < qn doremi -1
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

    // Ranked suggestions for `prefix` (the start of `typed_word`) typed in the editor showing `path`.
    // Sources: the current buffer, other open buffers of the same type, the project index
    // and the syntax's keywords. Within a match tier, words from the current buffer rank first
    // (more uses = higher), then other open buffers, then the rest of the project.
    static fn matches string prefix, string typed_word, string path, List<string> *current, vector<string> keywords => vector<CompletionMatch>
        refresh(path)
        let ext = extension(path)
        let with_definitions = ext == "ha"
        unordered_map<string, int> local = {}
        unordered_map<string, int> open = {}
        unordered_map<string, CompletionWord> definitions = {}
        scan_lines(current->as_vec_ptr(), with_definitions, &local, &definitions)
        // The word being typed is not a suggestion unless it is also used elsewhere
        let typed = local.find(typed_word)
        if typed != local.end()
            typed->second -= 1
            if typed->second <= 0 do local.erase(typed)
        ;
        foreach b in buffers
            if b.text == current do continue
            if extension(*b.path) != ext do continue
            scan_lines(b.text->as_vec_ptr(), with_definitions, &open, &definitions)
        ;

        unordered_map<string, CompletionMatch> found = {}
        foreach kv in map_entries(&definitions) do add_candidate(&found, prefix, kv.first, kv.second.detail, kv.second.kind, 10)
        foreach kv in map_entries(&local) do add_candidate(&found, prefix, kv.first, "", ' ', 30 + min(kv.second, 20) * 2)
        foreach kv in map_entries(&open) do add_candidate(&found, prefix, kv.first, "", ' ', 15 + min(kv.second, 10))
        if index_ext == ext
            foreach kv in map_entries(&index)
                let bonus = min(kv.second.count, 10) / 2 + (kv.second.detail.size() > 0 ? 3 : 0)
                add_candidate(&found, prefix, kv.first, kv.second.detail, kv.second.kind, bonus)
            ;
        ;
        foreach k in keywords do add_candidate(&found, prefix, k, "", 'k', 0)

        vector<CompletionMatch> result = {}
        foreach kv in map_entries(&found) do result.push_back(kv.second)
        sort(result.begin(), result.end(), &completion_match_comparer)
        if result.size() > max_matches() do result.resize(max_matches())
        return result
    ;
;
