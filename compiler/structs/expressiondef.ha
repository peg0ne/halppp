struct Expression
    Option<Condition> e_condition = None<Condition>()
    Option<For> e_for = None<For>()
    Option<Select> e_select = None<Select>()
    Option<Variable> e_declaration = None<Variable>()
    Option<MatchDef> e_matcher = None<MatchDef>()
    Option<string> line = None<string>()
    Option<string> raw_line = None<string>()
    int src_line = 0
    string src_file = EMPTY
    Expression => do return
    Expression Condition conditions => 
        this->e_condition = Some(conditions)
    ;
    Expression For fors => 
        this->e_for = Some(fors)
    ;
    Expression Select selects => 
        this->e_select = Some(selects)
    ;
    Expression Variable declaration =>
        this->e_declaration = Some(declaration)
    ;
    Expression MatchDef matcher =>
        this->e_matcher = Some(matcher)
    ;
    Expression string line =>
        this->line = Some(line)
    ;
    Expression string line, bool is_raw =>
        if is_raw do this->raw_line = Some(line)
        else do this->line = Some(line)
    ;
    Expression Option<Condition> conditions, Option<For> fors, Option<Variable> declaration, Option<string> line =>
        this->e_condition = conditions
        this->e_for = fors
        this->e_declaration = declaration
        this->line = line
    ;
    fn to_cpp int indentation => string doremi expr_to_cpp(this, indentation)
;

// A #line directive on its own line is valid anywhere between tokens, even mid-statement
fn expr_to_cpp Expression *self, int indent => string
    let body = expr_body_to_cpp(self, indent)
    if self->src_line <= 0 || self->raw_line.is_some() doremi body
    let file = ""
    foreach c in self->src_file
        if c == '\\' || c == '"' do file += '\\'
        file += c
    ;
    // Leading newlines (e.g. from `do`) would push the code below the line the directive names
    let start = body.find_first_not_of(" \t\n")
    if start == string::npos doremi body
    return $"\n#line {self->src_line} \"{file}\"\n{body.substr(start)}"
;

// Shared headers leave out #line, so editing one line doesn't change program.h
// (which would rebuild every unit)
fn strip_line_directives string code => string
    let result = ""
    let line = ""
    foreach c in code
        line += c
        if c != '\n' do continue
        if !String(line).starts_with("#line ") do result += line
        line = ""
    ;
    if !String(line).starts_with("#line ") do result += line
    return result
;

fn expr_body_to_cpp Expression *self, int indent => string
    let condition = self->e_condition
    let foreacher = self->e_for
    let selects = self->e_select
    let declaration = self->e_declaration
    let matcher = self->e_matcher
    let line = self->line
    let raw_line = self->raw_line
    let expression = ""

    select c from condition doremi c.to_cpp(indent + 1)
    select f from foreacher doremi f.to_cpp(indent + 1)
    select s from selects doremi s.to_cpp(indent + 1)
    select d from declaration doremi d.to_cpp(indent + 1, LINE_END)
    select m from matcher doremi m.to_cpp()
    select r from raw_line doremi r

    for i until indent do expression += TAB
    let line_value = line.value_or(EMPTY)
    let line_str = String(line_value)
    if line_value.size() != 0
        expression += line_value
        // The exact labels switch makes, not a variable like default_size
        let is_case = line_str.starts_with("case ")
        let is_default = line_value == "default:\n"
        if !is_case && !is_default do expression += LINE_END
    ;
    return expression
;
