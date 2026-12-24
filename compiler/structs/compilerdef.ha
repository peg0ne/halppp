struct Compiler
    Program *program
    Peekable<AstToken> ast
    vector<string> arguments = {}
    // inc/use/get entries seen in this file, to only hint about duplicates within one file
    vector<string> file_imports = {}
    List<string> current_text = List<string>({"\033[0m>>"})
    int current_line = 0
    // The .ha file being compiled, for #line directives (empty: don't emit any)
    string source_file = EMPTY
    Compiler Program *p, Peekable<AstToken> ast, int extra_lines =>
        this->program = p
        this->ast = ast
        this->current_line -= extra_lines
    ;
    fn recap => string
        let current = current_line - 2
        while current_text.len() < 7
            select n from next(true) do continue
            break
        ;
        let s = "\n"
        foreach line in current_text
            let nr = to_string(current)
            s += $"{nr} {line}\n"
            current++
        ;
        return s
    ;
    fn size => int doremi ast.size()
    fn next => Option<AstToken> doremi next(false)
    fn next bool is_err => Option<AstToken>
        //println(ast.peek().value_or(AstToken()).to_string())
        let len = current_text.len()
        if len == 0 do current_text.add("\033[0m>> ")
        select peeked from ast.peek()
            current_line += lines_in(peeked)
            if peeked.token == Token::NewLine
                if !is_err && len > 3 do current_text.remove(0)
                current_text.add("\033[0m>> ")
            ;
            else
                select last from current_text.last()
                    if !is_err
                        last += $"\033[034m{peeked.name}\033[0m "
                    ;
                    else
                        last += $"\033[031m{peeked.name}\033[0m "
                    ;
                    let vec = current_text.as_vec_ptr()
                    vec->at(len - 1) = last
                ;
            ;
        ;
        return ast.next()
    ;
    fn peek => Option<AstToken> doremi ast.peek()
    fn prev => Option<AstToken>
        let previous = ast.prev()
        select token from previous do current_line -= lines_in(token)
        return previous
    ;
    // Calls and strings are one token, and can span lines. A raw line has its own NewLine after it
    fn lines_in AstToken token => int
        if token.token == Token::NewLine doremi 1
        if token.token == Token::Raw doremi 0
        let lines = 0
        foreach c in token.name
            if c == '\n' do lines++
        ;
        return lines
    ;
    fn add Function function => do program->functions.push_back(function)
    fn add Class class_obj => do program->classes.push_back(class_obj)
    fn add Enum enum_def => do program->enums.push_back(enum_def)
    fn add Global global => do program->global.push_back(global)
    fn add_inc vector<string> includes =>
        foreach i in includes do program->includes.push_back(Include(i))
    ;
    fn add_use vector<string> usings =>
        foreach i in usings do program->usings.push_back(Uses(i))
    ;
    fn add_get string path => do program->gets.push_back(path)
    // Records an import for this file, returns false if the file already had it
    fn add_file_import string kind, string id => bool
        // The prelude the compiler adds to the main file (lines <= 0) isn't the user's
        if current_line <= 0 doremi true
        let key = $"{kind}:{id}"
        foreach i in file_imports
            if i == key doremi false
        ;
        file_imports.push_back(key)
        return true
    ;
    fn add_arg string arg => do arguments.push_back(String(arg).replace(QUOTE, EMPTY))
    fn add_args vector<string> args =>
        foreach i in args do arguments.push_back(i)
    ;
    fn has_use string id => bool
        foreach i in program->usings
            if i.usings == id doremi true
        ;
        return false
    ;
    fn has_function string id => bool
        foreach i in program->functions
            if i.id == id doremi true
        ;
        return false
    ;
    fn has_class string id => bool
        foreach i in program->classes
            if i.id == id doremi true
        ;
        return false
    ;
    fn get_class string id => Option<Class>
        foreach i in program->classes
            if i.id == id doremi Some(i)
        ;
        return None<Class>()
    ;
    fn has_inc string id => bool
        foreach i in program->includes
            if i.include == id doremi true
        ;
        return false
    ;
    fn has_get string path => bool
        foreach i in program->gets
            if i == path doremi true
        ;
        return false
    ;
    fn has_enum string id => bool
        foreach i in program->enums
            if i.name == id doremi true
        ;
        return false
    ;
    fn has_glob string id => bool
        foreach g in program->global
            foreach v in g.variables
                if v.v_type == id doremi true
            ;
        ;
        return false
    ;
    fn has_enum_name string id => bool
        foreach e in program->enums
            foreach j in e.enums
                if j.name == id doremi true
            ;
        ;
        return false
    ;
;
