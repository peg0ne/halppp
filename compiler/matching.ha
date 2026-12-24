fn match_construct Compiler *compiler_t => Expression doremi match_construct(compiler_t, None<string>(), false)
fn match_construct Compiler *compiler_t, Option<string> id, bool is_let => Expression doremi match_construct(compiler_t, id, is_let, false)
fn match_construct Compiler *compiler_t, Option<string> id, bool is_let, bool is_return => Expression
    let matcher = ""
    let place = $"{compiler_t->source_file}:{compiler_t->current_line + 1}"
    vector<string> statments = {}
    vector<MatchLines> internal = {}
    vector<string> operators = {}
    //Expression to match
    loop 
        let x = next_or_exit(compiler_t, "[Match] requires some kind of expression to match")
        if x.token == Token::NewLine do break
        if x.token == Token::Eof dobr error("[Match] missing expression", compiler_t->recap())
        if x.is_do() dobr error("[Match] do is not valid in start expression", compiler_t->recap())
        if x.is_base() dobr error("[Match] Token is not valid in start expression", compiler_t->recap())
        matcher += x.name
    ;
    //Statements to match
    skip_new_lines(compiler_t)
    loop
        let op = "=="
        let adv_token = Token::UNKNOWN
        select peeked from compiler_t->peek()
            if peeked.is_adv_conditional()
                compiler_t->next()
                adv_token = peeked.token
            ;
            elif peeked.is_conditional() || peeked.token == Token::Period || peeked.token == Token::Pointer
                compiler_t->next()
                op = peeked.name
            ;
        ;
        if adv_token != Token::UNKNOWN
            operators.push_back(EMPTY)
            statments.push_back(match_adv_statements(compiler_t, adv_token))
        ;
        else
            operators.push_back(op)
            statments.push_back(match_statements(compiler_t))
        ;
        internal.push_back(match_lines(compiler_t))
        skip_new_lines(compiler_t)
        if try_get(compiler_t, Token::SemiColon)
            next_or_exit(compiler_t, "[Match] Missing ; at the end")
            break
        ;
        elif try_get(compiler_t, Token::Eof) do error("[Match] Unclosed match statement", compiler_t->recap())
    ;
    let match_def = MatchDef(matcher, statments, internal, id, is_let, operators)
    match_def.is_return = is_return
    if (id.is_some() || is_return) && !has_default_case(statments)
        let enum_match = enum_match_construct(statments, operators)
        let is_enum = enum_match.enum_name.size() > 0 && compiler_t->source_file.size() > 0
        if is_let && !is_enum do error(needs_default_error(place), "")
        if is_enum
            enum_match.place = place
            enum_match.is_let = is_let
            compiler_t->program->enum_matches.push_back(enum_match)
            if is_let || is_value_of(compiler_t->program, enum_match) do match_def.exhaustive_place = place
        ;
    ;
    return Expression(match_def)
; 

fn match_statements Compiler *compiler_t => string
    let statement = ""
    loop
        let x = next_or_exit(compiler_t, "[Match] statement not finalized")
        if x.token == Token::CoolArrow do break
        if x.token == Token::Eof do break
        statement += x.name
    ;
    return statement
;

fn match_adv_statements Compiler *compiler_t, Token adv => string
    let op = "=="
    let sep = " && "
    switch adv
        case Token::AllLessOrEquals dobr op = "<="
        case Token::AllLessThan dobr op = "<"
        case Token::AllMoreOrEquals dobr op = ">="
        case Token::AllMoreThan dobr op = ">"
        case Token::AllNotEquals dobr op = "!="
        case Token::AnyEquals dobr sep = " || "
        default do break
    ;
    let statement = $"_match_expr_ {op} "
    loop
        let x = next_or_exit(compiler_t, "[Match] statement not finalized")
        if x.token == Token::CoolArrow do break
        if x.token == Token::Eof do break
        if x.token == Token::Colon doco statement += $"{sep}_match_expr_ {op} "
        statement += x.name
    ;
    return statement
;

fn match_lines Compiler *compiler_t => MatchLines
    let lines = MatchLines()
    let x = next_or_exit(compiler_t, "[Match] expected some expression")
    if x.is_do()
        lines.lines.push_back(expression_construct(compiler_t, x, true).to_cpp(2))
        return lines
    ;
    loop
        match x.token
        Token::SemiColon => do break
        Token::Eof => do break
        Token::NewLine => doco x = next_or_exit(compiler_t, "[Match] expected some expression")
        Token::Foreach => do lines.lines.push_back(for_construct(compiler_t, true).to_cpp(2))
        Token::For => do lines.lines.push_back(for_construct(compiler_t, false).to_cpp(2))
        Token::Condition => do lines.lines.push_back(condition_construct(compiler_t, x.name).to_cpp(2))
        Token::Switch => do lines.lines.push_back(switch_construct(compiler_t).to_cpp(2))
        Token::Select => do lines.lines.push_back(select_construct(compiler_t).to_cpp(2))
        Token::Match => do lines.lines.push_back(match_construct(compiler_t).to_cpp(2))
        _ => do lines.lines.push_back(expression_construct(compiler_t, x).to_cpp(2))
        ;
        x = next_or_exit(compiler_t, "[Match] expected some expression")
    ;
    return lines
;

// Blank lines and comments between the cases
fn skip_new_lines Compiler *compiler_t =>
    while try_get(compiler_t, Token::NewLine)
        next_or_exit(compiler_t, "[Match] Match is not closed")
    ;
;

fn needs_default_error string place => string doremi $"[Match] {place}: the result is used, so it needs a _ case"

fn has_default_case vector<string> statments => bool
    foreach statment in statments
        if statment == "_" doremi true
    ;
    return false
;

// The enum and values of the cases, without an enum_name if any case isn't a plain value of it
fn enum_match_construct vector<string> statments, vector<string> operators => EnumMatch
    let result = EnumMatch()
    foreach i, statment in statments
        // =|= cases are written out as `_match_expr_ == A::B || _match_expr_ == A::C`
        let is_any = operators[i].size() == 0
        if !is_any && operators[i] != "==" doremi EnumMatch()
        let value = ""
        let arms = String(statment).replace(" ", "")
        if is_any
            arms = String(arms).replace("_match_expr_==", "")
            arms = String(arms).replace("||", "|")
        ;
        arms.push_back('|')
        foreach c in arms
            if c != '|'
                if !isalnum(c) && c != '_' && c != ':' doremi EnumMatch()
                value += c
                continue
            ;
            let split = value.rfind("::")
            if split == string::npos || split == 0 doremi EnumMatch()
            // geometry::Kind::Circle is a value of Kind
            let enum_name = value.substr(0, split)
            let scope = enum_name.rfind("::")
            if scope != string::npos do enum_name = enum_name.substr(scope + 2)
            if result.enum_name.size() > 0 && result.enum_name != enum_name doremi EnumMatch()
            result.enum_name = enum_name
            result.values.push_back(value.substr(split + 2))
            value = ""
        ;
    ;
    return result
;

// False for a C++ enum that only shares its name with one of ours
fn is_value_of Program *program, EnumMatch enum_match => bool
    foreach e in program->enums
        if e.name != enum_match.enum_name do continue
        foreach value in enum_match.values
            let found = false
            foreach member in e.enums
                if value == member.name dobr found = true
            ;
            if !found doremi false
        ;
        return true
    ;
    return false
;

fn check_enum_matches Program *program =>
    foreach enum_match in program->enum_matches
        let is_known = false
        let missing = ""
        foreach e in program->enums
            if e.name != enum_match.enum_name do continue
            // One shared value is enough here: the others are typos, which g++ explains better
            foreach member in e.enums
                foreach value in enum_match.values
                    if value == member.name do is_known = true
                ;
            ;
            if !is_value_of(program, enum_match) do break
            foreach member in e.enums
                let handled = false
                foreach value in enum_match.values
                    if value == member.name dobr handled = true
                ;
                if handled do continue
                if missing.size() > 0 do missing += ", "
                missing += $"{e.name}::{member.name}"
            ;
        ;
        // A::B that isn't one of our enums, like a constant from C++
        if !is_known && enum_match.is_let do error(needs_default_error(enum_match.place), "")
        if missing.size() > 0 do error($"[Match] {enum_match.place}: missing {missing}, add it or a _ case", "")
    ;
;
