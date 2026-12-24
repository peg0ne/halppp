get => ast_helpers

fn ast_create string content => vector<AstToken> doremi ast_create(content, 0)
fn ast_create string content, int line_offset => vector<AstToken>
    vector<char> vec = {}
    foreach i in content do vec.push_back(i)
    let peekable = Peekable<char>(vec)
    string id = EMPTY
    vector<AstToken> ast = {}
    int current_line = 1
    loop
        try_append_raw(peekable, ast)
        if next_is_none(peekable) dobr try_add_token(id, ast, peekable, current_line)
        let c = peekable.next().value_or(' ')
        let last_known_index = peekable.index()
        select pair from try_get_pair(peekable, c)
            id = try_add_token(id, ast, peekable, current_line)
            doco try_add_token(pair, ast, peekable, current_line)
        ;
        select concat from try_get_concat(peekable, c)
            id = try_add_token(id, ast, peekable, current_line)
            doco try_add_token(concat, ast, peekable, current_line)
        ;
        select matching from try_get_matching(peekable, c)
            id = try_add_token(id, ast, peekable, current_line)
            doco try_add_token(matching, ast, peekable, current_line)
        ;
        select adv_condition from try_get_advanced_condition(peekable, id, c)
            id = try_add_token(adv_condition, ast, peekable, current_line)
            peekable.next()
            peekable.next()
            continue
        ;
        // Identifiers may not contain numbers, e.g. `var1`
        if is_char_number_t(c) && id.size() > 0 && !is_str_tokens(id)
            // Counted here, as strings, calls and raw lines can hold newlines too
            let line = 1 - line_offset
            for i until peekable.index()
                if vec[i] == '\n' do line++
            ;
            string digit(1, c)
            error($"[Lexer] Identifiers cannot contain numbers: {id}{digit}... (line {line})", "")
        ;
        select num from try_get_num(peekable, c)
            id = try_add_token(id, ast, peekable, current_line)
            ast.push_back(num)
            doco ast[ast.size() - 1].line = current_line
        ;
        string ch(1, c)
        if !is_both_token(id, c)
            id = try_add_token(id, ast, peekable, current_line)
            if peekable.index() != last_known_index do continue
            if !is_white_space(c) doco id += ch
        ;
        if is_both_token(id, c) && is_str_tokens(id + ch) doco id += ch
        elif is_char_token(c)
            id = try_add_token(id, ast, peekable, current_line)
            if peekable.index() != last_known_index do continue
            ast.push_back(AstToken(c))
            ast[ast.size() - 1].line = current_line
            if c == '\n' do current_line++
            continue
        ;
        elif is_white_space(c)
            id = try_add_token(id, ast, peekable, current_line)
            continue
        ;
        id += ch
    ;
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    ast.push_back(AstToken("EOF"))
    ast[ast.size() - 1].line = current_line
    return ast
;

fn try_add_token string id, vector<AstToken> &ast, Peekable<char> &peekable, int &line => string
    if id.size() == 0 doremi id
    let consumed_newline = false
    if id == "//"
        loop
            let next = peekable.next().value_or('\n')
            if next == '\n' do break
        ;
        id = "\n"
        consumed_newline = true
    ;
    ast.push_back(AstToken(id))
    ast[ast.size() - 1].line = line
    if consumed_newline do line++
    return EMPTY
;

fn is_str_tokens string s => bool
    if s.size() == 0 doremi false
    foreach i in s
        if !is_char_token(i) doremi false
    ;
    return !Token_t(s).is_id()
;
fn is_char_token char ch => bool
    string s(1,ch)
    return !Token_t(s).is_id()
;
fn is_char_number_t char ch => bool
    string s(1,ch)
    return Token_t(s).is_num()
;
fn try_get_dbl Peekable<char> *peekable, char ch => Option<string>
    let peek = peekable->peek()
    if peek.is_none() || peek.value_or(' ') != ch doremi None<string>()
    peekable->next()
    string dbl(1, ch)
    return Some(dbl + dbl)
;

fn get_pair Peekable<char> *peekable, char ch, char endch => string
    let escaped = false
    string matching(1, ch)
    loop
        let c_opt = peekable->next()
        if c_opt.is_none() doremi matching
        let c = c_opt.value_or(' ')
        if c == '$' && peekable->peek().value_or(' ') == '"'
            matching += get_concat(peekable)
            continue
        ;
        string matchbuf(1, c)
        if c == '\'' doco matching += get_matching(peekable, '\'')
        elif c == '"' doco matching += get_matching(peekable, '"')
        elif c == ch doco matching += get_pair(peekable, ch, endch)
        matching += matchbuf
        if c == endch doremi matching
    ;
;

fn get_matching Peekable<char> *peekable, char ch => string
    let escaped = false
    string matching(1, ch)
    loop
        let c_opt = peekable->next()
        if c_opt.is_none() doremi matching
        let c = c_opt.value_or(' ')
        string matchbuf(1, c)
        matching += matchbuf
        if c == ch && !escaped doremi matching
        escaped = !escaped && c == '\\'
    ;
;

fn get_concat Peekable<char> *peekable => string
    peekable->next()
    string concat = "\""
    let escaped = false
    let depth = 0
    loop
        let c_opt = peekable->next()
        if c_opt.is_none() doremi concat
        let c = c_opt.value_or(' ')
        if depth > 0
            if c == '"' doco concat += get_matching(peekable, '"')
            if c == '\'' doco concat += get_matching(peekable, '\'')
            if c == '{' do depth++
            if c == '}' do depth--
            if depth == 0 doco concat += ") + \""
            doco concat += c
        ;
        // {{ and }} are a literal brace, as in C#
        if (c == '{' || c == '}') && !escaped && peekable->peek().value_or(' ') == c
            peekable->next()
            doco concat += c
        ;
        if c == '{' && !escaped
            depth = 1
            concat += "\" + to_string("
        ;
        else do concat += c
        if c == '"' && !escaped doremi concat
        escaped = !escaped && c == '\\'
    ;
;

fn collect_num Peekable<char> *peekable, char ch => AstToken
    string num(1, ch)
    let is_float = false
    let token = AstToken()
    loop
        let peeked = peekable->peek().value_or(' ')
        // A number ends at the first char that can't be part of a literal.
        // Letters/underscore are kept for suffixes and hex (1.5f, 10u, 0x1F),
        // but `..` is a range operator, not a decimal point (0..10).
        let next_peeked = peekable->at(peekable->index() + 1).value_or(' ')
        let is_range = peeked == '.' && next_peeked == '.'
        if is_range || (!isalnum(peeked) && peeked != '.' && peeked != '_')
            token.name = num
            token.token = is_float ? Token::Float : Token::Number
            token.t = Token_t("0")
            token.t.t = is_float ? Token::Float : Token::Number
            return token
        ;
        if peeked == '.' do is_float = true
        peekable->next()
        string numbuf(1, peeked)
        num += numbuf
    ;
;

fn try_collect_raw Peekable<char> *peekable => string
    let raw_str = ""
    loop
        let c_opt = peekable->next()
        select c from c_opt
            raw_str += c
            if c == '\n' doremi raw_str
            continue
        ;
        return raw_str
    ;
;
