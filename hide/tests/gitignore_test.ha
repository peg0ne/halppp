// Checks hide's .gitignore matching: build with `halppp gitignore_test.ha -r` and run `./gitignore_test` from this folder.
get => option, files, stringextensions, print
get => ../src/components/GitIgnore

class GitIgnoreTest
pub
    static int failures
    static fn check vector<string> lines, string path, bool is_dir, bool expected =>
        vector<IgnoreRule> rules = {}
        foreach line in lines
            let rule = IgnoreRule()
            if GitIgnore::parse_line(line, &rule) do rules.push_back(rule)
        ;
        let got = GitIgnore::is_ignored(&rules, path, is_dir)
        let rule_text = ""
        foreach line in lines do rule_text += $"[{line}]"
        let kind = is_dir ? "dir" : "file"
        if got == expected
            println($"PASS {rule_text} {kind} {path} -> {got}")
            return
        ;
        failures++
        println($"FAIL {rule_text} {kind} {path} -> {got}, expected {expected}")
    ;
;

fn main =>
    GitIgnoreTest::check({"*.o"}, "a.o", false, true)
    GitIgnoreTest::check({"*.o"}, "src/b.o", false, true)
    GitIgnoreTest::check({"*.o"}, "a.c", false, false)
    GitIgnoreTest::check({"build/"}, "build", true, true)
    GitIgnoreTest::check({"build/"}, "src/build", true, true)
    GitIgnoreTest::check({"build/"}, "build", false, false)
    GitIgnoreTest::check({"/bin"}, "bin", true, true)
    GitIgnoreTest::check({"/bin"}, "src/bin", true, false)
    GitIgnoreTest::check({"docs/*.md"}, "docs/a.md", false, true)
    GitIgnoreTest::check({"docs/*.md"}, "docs/x/a.md", false, false)
    GitIgnoreTest::check({"docs/*.md"}, "a.md", false, false)
    GitIgnoreTest::check({"**/cache"}, "cache", true, true)
    GitIgnoreTest::check({"**/cache"}, "a/b/cache", true, true)
    GitIgnoreTest::check({"a/**/z"}, "a/z", false, true)
    GitIgnoreTest::check({"a/**/z"}, "a/x/y/z", false, true)
    GitIgnoreTest::check({"*.o", "!keep.o"}, "keep.o", false, false)
    GitIgnoreTest::check({"*.o", "!keep.o"}, "drop.o", false, true)
    GitIgnoreTest::check({"# comment", "", "tmp"}, "tmp", false, true)
    GitIgnoreTest::check({".halppp-cache/"}, "hide/src/.halppp-cache", true, true)
    println(GitIgnoreTest::failures == 0 ? "all passed" : $"{GitIgnoreTest::failures} failed")
    exit(GitIgnoreTest::failures == 0 ? 0 : 1)
;
