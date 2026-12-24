struct Compiler
    Program *program
    Peekable<AstToken> ast
    vector<string> arguments = {}
    // inc/use/get entries seen in this file, to only hint about duplicates within one file
    vector<string> file_imports = {}
    int current_line = 0
    // The .ha file being compiled, for #line directives (empty: don't emit any)
    string source_file = EMPTY
    Compiler Program *p, Peekable<AstToken> ast, int extra_lines =>
        this->program = p
        this->ast = ast
        this->current_line -= extra_lines
    ;
    // The lines around the current one, blue up to the error and red after it
    fn recap => string
        let error_index = ast.index()
        let first = current_line - 2
        let last = current_line + 4
        // Back up to the start of the first line
        let index = error_index
        let line = current_line + 1
        while index > 0
            let before = ast.at(index - 1).value_or(AstToken())
            if before.token == Token::NewLine && line <= first do break
            line -= lines_in(before)
            index--
        ;
        let result = "\n"
        let row = ""
        while line <= last
            let token = ast.at(index).value_or(AstToken("EOF"))
            let color = index < error_index ? "\033[034m" : "\033[031m"
            index++
            row += color
            // One token can span lines
            foreach c in token.name
                // Rows don't show indentation
                if c == '\r' || (row == color && c == ' ') do continue
                if c != '\n' doco row += c
                if token.token == Token::Raw do continue
                result += recap_row(line, first, last, row)
                row = color
                line++
            ;
            if token.token == Token::NewLine do row = ""
            else do row += "\033[0m "
            // The file ends with several, a single one is EOF from C
            if token.token == Token::Eof && ast.at(index).value_or(token).token == Token::Eof do break
        ;
        return result + recap_row(line, first, last, row)
    ;
    // Lines below 1 are what the compiler adds to the main file
    fn recap_row int line, int first, int last, string row => string
        if line < 1 || line < first || line > last doremi ""
        return $"{line} \033[0m>> {row}\033[0m\n"
    ;
    fn size => int doremi ast.size()
    fn next => Option<AstToken>
        select peeked from ast.peek() do current_line += lines_in(peeked)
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
