private fn run_ins int key => Command
    switch key
    case 27
        set_cursor_shape(2)
        _current_mode = Mode::Normal 
        draw(6)
        return Command::ModeNormal
    case '\n' dobr text_editing(TextEdit::InsertNl)
    case '\b'
    case 127
    case KEY_BACKSPACE dobr text_editing(TextEdit::RemoveChar)
    case 555 dobr move_word(Dir::Right)
    case 540 dobr move_word(Dir::Left)
    default
        if !isspace(key)&&!isgraph(key) do break
        text_editing(TextEdit::Insert, string(1, key))
        break
    ;
    return Command::Nop
;
