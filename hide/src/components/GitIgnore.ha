inc => fnmatch.h

// One line of a .gitignore
struct IgnoreRule
    string pattern = ""
    bool negate = false
    bool dir_only = false
    // Contains a `/`: matched against the path from the root instead of just the name
    bool anchored = false
    // Starts with `**/`: an anchored pattern that may start at any folder
    bool any_depth = false
    IgnoreRule => do return
;

// The .gitignore (and .git/info/exclude) of a folder, so project search skips what git skips.
// Nested .gitignore files in sub folders are not read
class GitIgnore
pub
    static fn parse_line string line, IgnoreRule *out => bool
        while line.size() > 0 && (line.back() == ' ' || line.back() == '\r' || line.back() == '\t') do line.pop_back()
        if line.size() == 0 || line[0] == '#' doremi false
        if line[0] == '!'
            out->negate = true
            line = line.substr(1)
        ;
        if line.size() > 0 && line[0] == '\\' do line = line.substr(1)
        if line.size() > 0 && line.back() == '/'
            out->dir_only = true
            line.pop_back()
        ;
        if line.size() >= 3 && line.compare(0, 3, "**/") == 0
            out->any_depth = true
            line = line.substr(3)
        ;
        if line.size() > 0 && line[0] == '/'
            out->anchored = true
            line = line.substr(1)
        ;
        if line.find('/') != string::npos do out->anchored = true
        if line.size() == 0 doremi false
        out->pattern = line
        return true
    ;
    static fn load string root => vector<IgnoreRule>
        vector<IgnoreRule> rules = {}
        foreach file in vector<string>({$"{root}/.gitignore", $"{root}/.git/info/exclude"})
            foreach line in readlines(file)
                let rule = IgnoreRule()
                if parse_line(line, &rule) do rules.push_back(rule)
            ;
        ;
        return rules
    ;
    static fn rule_matches IgnoreRule *rule, string path, bool is_dir => bool
        if rule->dir_only && !is_dir doremi false
        let slash = path.rfind('/')
        let name = slash == string::npos ? path : path.substr(slash + 1)
        if !rule->anchored doremi fnmatch(rule->pattern.c_str(), name.c_str(), 0) == 0
        // `a/**/b` style patterns: let `*` cross folders as a fallback
        let deep = rule->pattern.find("**") != string::npos
        if !rule->any_depth
            if fnmatch(rule->pattern.c_str(), path.c_str(), FNM_PATHNAME) == 0 doremi true
            if !deep doremi false
            if fnmatch(rule->pattern.c_str(), path.c_str(), 0) == 0 doremi true
            // `a/**/z` also matches `a/z`
            let collapsed = String(rule->pattern).replace("/**/", "/")
            return fnmatch(collapsed.c_str(), path.c_str(), FNM_PATHNAME) == 0
        ;
        // `**/a/b`: a/b starting at any folder
        int start = 0
        loop
            let tail = path.substr(start)
            if fnmatch(rule->pattern.c_str(), tail.c_str(), FNM_PATHNAME) == 0 doremi true
            let next = path.find('/', start)
            if next == string::npos doremi false
            start = next + 1
        ;
    ;
    // `path` is relative to the folder the rules were loaded from. The last matching rule decides
    static fn is_ignored const vector<IgnoreRule> *rules, string path, bool is_dir => bool
        let ignored = false
        for i until rules->size()
            let rule = rules->at(i)
            if rule_matches(&rule, path, is_dir) do ignored = !rule.negate
        ;
        return ignored
    ;
;
