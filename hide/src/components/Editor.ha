get => textediting/[Edits, Sorting]
get => Lgrep, CommandPallete, LSP, Completion

// One edit for undo/redo: lines [start, start + before.size()) became `after`
struct UndoStep
    int start = 0
    vector<string> before = {}
    vector<string> after = {}
    Vector cursor_before = Vector(0,0)
    Vector cursor_after = Vector(0,0)
    UndoStep => do return
;

class Editor => IContent
    string _path = ""
    bool _num_diff = false
    bool _check_errors = false
    String _modifier = String("")
    List<Vector> _selections = List<Vector>()
    List<string> _previously_opened_files = List<string>()
    List<int> _position_in_documents = List<int>()
    int _position_in_history = 0
    Vector _selector = Vector(0,0)
    Vector _offset = Vector(0,0)
    Vector _global_size = Vector(COLS,LINES)
    IContainer *_header = new IContainer(Fill::Static, Vector(0,1))
    IContainer *_lines = new IContainer(Fill::Static, Vector(5,0))
    IContainer *_content = new IContainer()
    HorizontalLayout *_base = new HorizontalLayout()
    vector<string> *_shared_buffer
    IContainer *_status_line
    CommandPallete *_command_pallete
    Mode _current_mode = Mode::Normal
    bool _in_suggestions = false
    vector<UndoStep> _undo_history = {}
    vector<UndoStep> _redo_history = {}
    // The text as of the last recorded edit, to diff the next one against
    vector<string> _shadow = {}
    Vector _pending_cursor = Vector(0,0)
    // >0 while text_editing runs; edits nested in it belong to the same undo step
    int _edit_depth = 0
    Editor string path, vector<string> *shared_buffer, IContainer *status_line, CommandPallete *command_pallete =>
        _origin = new VerticalLayout(Fill::FlexCustom)
        _highlighter = Some(new Highlighter(path))
        _status_line = status_line
        _command_pallete = command_pallete

        _lines->SetColor(3)
        _header->SetColor(5)
        _content->SetColor(0)

        _base->add(_lines)
        _base->add(_content)
        _origin->add(_header)
        _origin->add(_base)
        _shared_buffer = shared_buffer
        Completion::add_buffer(&_text, &_path)
        open(path)
    ;
    // Undo history used to live in <file>.json; it is kept in memory now,
    // the old file is only removed in case an older hide left one behind
    fn json_path => string doremi $"{_path}.json"
    fn clear_history =>
        _undo_history.clear()
        _redo_history.clear()
        _shadow = _text.as_vec()
        remove(json_path())
    ;
pub 
    fn path => string doremi _path
    fn Offset => Vector doremi _origin->Offset()
    fn is_active => bool doremi _origin->Active()
    fn set_active bool active => do _origin->SetActive(active)
    fn set_syntax string syntax =>
        select h from _highlighter do delete(h)
        _highlighter = Some(new Highlighter($"temp.{syntax}"))
    ;
    fn open string path, int found_at_line = 0, bool is_navigate = false =>
        clear_history()
        if _path != path
            if _position_in_documents.len() > 0 && !is_navigate
                let pos_vec = _position_in_documents.as_vec_ptr()
                pos_vec->at(_position_in_history) = _selector.y + 1
            ;
            _offset = Vector(0,0)
            _selector = Vector(0,0)
            _selections.clear()
            _path = path
            select h from _highlighter
                h->destruct()
                delete(h)
            ;
            _highlighter = Some(new Highlighter(path))
            _header->SetLabel($"| {_path}")
            clear_history()
        ;
        _text = readlines(_path)
        _shadow = _text.as_vec()
        _content->SetContent(_text)
        Completion::refresh(_path)
        move_to(found_at_line)
        center_on_cursor()
        if !is_navigate && _path != ""
            _previously_opened_files.add(_path)
            _position_in_documents.add(found_at_line)
            _position_in_history = _previously_opened_files.size() - 1
        ;
    ;
    fn navigate bool is_forward =>
        let forward_pos = min(_position_in_history + 1, _previously_opened_files.size() - 1)
        let backward_pos = max(_position_in_history - 1, 0)
        let position_in_history = is_forward ? forward_pos : backward_pos
        if _position_in_history == position_in_history do return
        let pos_vec = _position_in_documents.as_vec_ptr()
        pos_vec->at(_position_in_history) = _selector.y + 1
        _position_in_history = position_in_history
        open(_previously_opened_files[_position_in_history], _position_in_documents[_position_in_history], true)
    ;
    fn close => Editor*
        set_active(false)
        Completion::remove_buffer(&_text)
        clear_history()
        delete(_header)
        delete(_lines)
        delete(_content)    
        delete(_base)
        select h from _highlighter do delete(h)
        return this
    ;
    fn modify_flex_size Dir dir =>
        let flex_size = _origin->GetCustomFill()
        switch dir
            case Dir::Up dobr _origin->SetCustomFill(Vector(flex_size.x + 10, flex_size.y + 10))
            case Dir::Down dobr _origin->SetCustomFill(Vector(flex_size.x - 10, flex_size.y - 10))
        ;
    ;
    fn get_internal_offset => Vector
        let size = _content->Size()
        let x = size.x - 1
        let y = size.y - 1
        if _selector.x < 0 do _selector.x = 0
        if _selector.y < 0 do _selector.y = 0
        if _selector.y > y + _offset.y
            _offset.y = _selector.y - y
        ;
        if _selector.x > x + _offset.x
            _offset.x = _selector.x - x
        ;
        if _selector.x < _offset.x
            _offset.x = _selector.x
        ;
        if _selector.y < _offset.y
            _offset.y = _selector.y
        ;
        return _offset
    ;
    fn draw short color = 5 =>
        if !is_active() do return
        let is_current = color == 6
        let internal_offset = get_internal_offset()

        //Header
        _header->SetColor(color)
        _header->SetLabel($"| {_path}")
        _header->draw()

        //Status
        vector<string> progress = {"▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"}
        let percent = _text.size() - 1 == 0 ? 1 : (double)_selector.y / (double)(_text.size() - 1)
        int current = 7*percent
        let cp = progress[min(current,7)]
        _status_line->SetLabel($" ◁ {_path} $ [{_selector.x},{_selector.y + 1}] {cp}{cp}")
        _status_line->draw()

        //Lines
        // Only the rows that fit are built: these used to cover the whole file on every draw
        int rows = _content->Size().y
        let vec = List<string>()
        for i until min((int)_text.size(), rows)
            let num = i + 1 + internal_offset.y
            if _num_diff && num != _selector.y + 1 do num = abs(_selector.y - num + 1)
            if num > _text.size() do continue
            vec.add(to_string(num))
        ;
        _lines->SetContent(vec)
        _lines->draw()

        //Content
        let buf = List<string>()
        for i until rows
            int index = internal_offset.y + i
            if index >= _text.size() do break
            let line = _text.at(index)
            buf.add(internal_offset.x >= line.size() ? "" : line.substr(internal_offset.x))
        ;

        _content->SetContent(buf)
        _content->draw()
        select highlighter from _highlighter
            highlighter->highlight(_content)
            highlighter->highlight(_status_line, true, -2)
            if _check_errors do highlighter->error_check(_content, _path, _text, internal_offset)
        ;

        mark_selections(is_current, internal_offset)
    ;
    fn mark_selections bool is_current, Vector internal_offset =>
        if !is_current do return
        let offset = _content->Offset()
        let vec = offset + _selector - internal_offset
        foreach s in _selections
            let s_vec = offset + s - internal_offset
            Ncurses::mark(s_vec, 5)
        ;
        Ncurses::mark_until(vec.y, offset.x - 5, 2, 5, true)
        if _current_mode == Mode::Insert do Ncurses::move_curs(vec)
        else do Ncurses::mark(vec, 4)
    ;
    fn to_complete_str => string
        let content = ""
        foreach i, line in _text
            content += line
            if i < _text.len() - 1 do content += "\n"
        ;
        return String(content).strip_end()
    ;
    fn has_changes => bool
        if _path == "" doremi false
        if _text.len() == 0 doremi false
        select content from read(_path)
            return String(content).strip_end() != to_complete_str()
        ;
        return true
    ;
    fn write_content => do write(to_complete_str() + "\n", _path)
    fn sort_selections => do sort(_selections.begin(), _selections.end(), &selection_comparer)
    fn sort_selections_rev => do sort(_selections.begin(), _selections.end(), &selection_comparer_rev)
    fn add_selector bool is_word = false =>
        _selections.add(_selector)
        if !is_word do try_move(Vector(0,1), &_selector)
        else do find()
    ;
    fn select_line =>
        let line = _text.at(_selector.y)
        if line.size() == 0 do return
        if _selector.x == line.size() - 1 && _selector.y < _text.size() - 1
            _selector.y++
            line = _text.at(_selector.y)
            if line.size() == 0 do return
        ;
        for i until _selections.size()
            if _selections.at(_selections.size() - 1 - i).y == _selector.y
                _selections.remove(_selections.size() - 1 - i)
            ;
        ;
        for i until line.size()
            _selections.add(Vector(i, _selector.y))
        ;
        _selector.x = line.size() - 1
    ;
    fn select_word =>
        _selections.clear()
        let x = _selector.x
        move_word_impl(Dir::Right, &_selector, true)
        for i until _selector.x - x
            _selections.add(Vector(_selector.x - i, _selector.y))
        ;
        _selector.x = x
    ;
    fn text_editing TextEdit te => do text_editing(te, None<string>(), false)
    fn text_editing TextEdit te, bool is_multi => do text_editing(te, None<string>(), is_multi)
    fn text_editing TextEdit te, string text => do text_editing(te, Some(text), false)
    fn text_editing TextEdit te, Option<string> text_opt, bool is_multi =>
        if _text.size() == 0 do _text.add("")
        content_change(te)
        _edit_depth++
        List<Vector*> selections = List<Vector*>({&_selector})
        let text = ""
        select t from text_opt do text = t
        for i until _selections.size()
            selections.add(_selections.at_ptr(i))
        ;
        sort(selections.begin(), selections.end(), &selection_comparer_ptr)
        let index = 0
        switch te
        case TextEdit::Tab
            foreach s in selections do tab(s)
            break
        case TextEdit::Untab
            foreach s in selections do untab(s)
            break
        case TextEdit::Insert
            foreach s in selections do insert_text(text, s)
            break
        case TextEdit::InsertNl
            sort(selections.begin(), selections.end(), &selection_comparer_rev_ptr)
            foreach s in selections do insert_nl(s, index++)
            break
        case TextEdit::RemoveChar
            foreach s in selections do remove_ch(s, true)
            break
        case TextEdit::DeleteChar
            foreach s in selections do remove_ch(s)
            break
        case TextEdit::DeleteLine
            foreach s in selections do delete_line(s, is_multi)
            move(Dir::Right, 0)
            break
        case TextEdit::DeleteFrom
            foreach s in selections do delete_from(s)
            break
        case TextEdit::DeleteWord
            foreach s in selections do delete_word(s, true)
            break
        case TextEdit::DeleteWordExlusive
            foreach s in selections do delete_word(s)
            break
        case TextEdit::PasteLine
            sort(selections.begin(), selections.end(), &selection_comparer_rev_ptr)
            foreach s in selections do paste_line(s)
            break
        case TextEdit::PasteWord
            foreach s in selections do paste_word(s)
            break
        case TextEdit::Upper
        case TextEdit::Lower
            foreach s in selections do change_case(s, te)
            break
        case TextEdit::CommentToggle
            foreach s in selections do comment_toggle(s)
            break
        default do break
        ;
        _edit_depth--
        if _edit_depth == 0 do checkpoint()
        // After the step is recorded, so each key typed in the popup is its own step
        if te == TextEdit::Insert do get_suggestions(text, &_selector)
    ;
    fn find bool is_reverse = false, bool should_move = true => string
        if _text.size() == 0 doremi ""
        let s = _text.at(_selector.y)
        if s.size() == 0 doremi ""
        let matches = re(s, R"(([A-z_]*))", 1)
        let matching = ""
        foreach m in matches
            if m.position > _selector.x do continue
            if m.reg_match.size() + m.position < _selector.x do continue
            matching = m.reg_match
            break
        ;
        if should_move do find(matching, is_reverse)
        return matching
    ;
    fn find string matching => bool doremi find(matching, "", false, false)
    fn find string matching, string replace => bool doremi find(matching, replace, false, true)
    fn find string matching, bool is_reverse => bool doremi find(matching, "", is_reverse, false)
    fn find string matching, string replace, bool is_reverse, bool is_replace => bool
        if _text.size() == 0 doremi false
        if matching == "" doremi false
        regex reg = regex(".*")
        vector<RegexMatch> matches = {}
        let y = 0
        let s = _text.at(_selector.y)
        let reg_str = $"(^|\\W)({matching}.*)($|\\W)"
        try {reg = regex(reg_str);} catch (...) {return false;}
        try {matches = re(s, reg, 2);} catch (...) {return false;}
        foreach m in matches
            if m.position <= _selector.x && !is_reverse do continue
            elif m.position == _selector.x do continue
            _selector.x = m.position
            if is_replace
                for i until matching.size()
                    remove_ch(&_selector)
                ;
                insert_text(replace, &_selector, false)
                return true
            ;
            return false
        ;
        if !is_reverse
            foreach line in _text
                if y <= _selector.y doco y++
                matches = re(line, reg, 2)
                if matches.size() > 0
                    _selector.x = matches[0].position
                    _selector.y = y
                    if is_replace
                        for i until matching.size()
                            remove_ch(&_selector)
                        ;
                        insert_text(replace, &_selector, false)
                        return true
                    ;
                    return false
                ;
                y++
            ;
        ;
        else
            y = _text.size() - 1
            for i until _text.size()
                if y >= _selector.y doco y--
                matches = re(_text.at(y), reg, 2)
                if matches.size() > 0
                    _selector.x = matches[matches.size()-1].position
                    _selector.y = y
                    if is_replace
                        for i until matching.size()
                            remove_ch(&_selector)
                        ;
                        insert_text(replace, &_selector, false)
                        return true
                    ;
                    return false
                ;
                y--
            ;
        ;
        return false
    ;
    fn tab Vector *pos =>
        let v = new Vector(0, pos->y)
        if pos->y > 0 && pos->y < _text.len()
            let previous_line = _text.at(pos->y - 1)
            let current_line = _text.at(pos->y)
            let previous_tab_text = 0
            let current_tab_text = 0
            let new_tab_text = ""
            foreach c in previous_line
                if c != ' ' do break
                previous_tab_text++ 
            ;
            foreach c in current_line
                if c != ' ' do break
                current_tab_text++
            ;
            let diff = max(previous_tab_text - current_tab_text, 0)
            if diff >= 1
                for i until diff do new_tab_text += " "
                insert_snippet(&_text, v, new_tab_text)
                delete(v)
                try_move(Vector(diff,0), pos)
                return
            ;
        ;
        insert_snippet(&_text, v, "    ")
        delete(v)
        try_move(Vector(4,0), pos)
    ;
    fn untab Vector *pos =>
        strip_front(&_text, pos, 4)
        if pos->x < 4 do try_move(Vector(-pos->x, 0), pos)
        else do try_move(Vector(-4,0), pos)
    ;
    fn insert_nl Vector *pos, int amount =>
        pos->y += amount
        insert_newline(&_text, pos)
        pos->y++
        pos->x = 0
    ;
    fn get_suggestions string text, Vector *pos, bool suggestions = true =>
        if _in_suggestions || !suggestions || pos != &_selector || text.size() != 1 do return
        let ch = text[0]
        let line = _selector.y < _text.size() ? _text.at(_selector.y) : ""
        let before = _selector.x >= 2 && _selector.x <= line.size() ? line[_selector.x - 2] : ' '
        // Words, and members after `.`, `->` and `::`
        let is_member = ch == '.' || (ch == '>' && before == '-') || (ch == ':' && before == ':')
        if !Completion::is_word_char(ch) && !is_member do return
        _in_suggestions = true
        show_suggestions()
        _in_suggestions = false
    ;
    fn accept_suggestion string prefix, string word =>
        if String(word).starts_with(prefix)
            text_editing(TextEdit::Insert, word.substr(prefix.size()))
            return
        ;
        for i until prefix.size() do text_editing(TextEdit::RemoveChar)
        text_editing(TextEdit::Insert, word)
    ;
    // Popup that follows typing: word characters and backspace refine it, Tab/Enter accept,
    // Up/Down (Ctrl-P/Ctrl-N) and PgUp/PgDn select, Shift-Tab closes,
    // anything else closes it and is handled as usual (Esc leaves insert mode)
    fn show_suggestions =>
        let selected = 0
        let scroll = 0
        loop
            vector<string> keywords = {}
            select highlighter from _highlighter do keywords = highlighter->wordlist()
            let completion = Completion::complete(&_text, _path, _selector.y, _selector.x, keywords)
            let prefix = completion.prefix
            let found = completion.matches
            int total = found.size()
            if total == 0 do return
            if selected >= total do selected = total - 1

            draw(6)
            let offset = _content->Offset()
            let size = _content->Size()
            let internal_offset = get_internal_offset()
            int cy = _selector.y - internal_offset.y
            int cx = _selector.x - internal_offset.x - prefix.size()

            // Below the line when there's room, otherwise above
            int space_below = size.y - 1 - cy - 2
            int space_above = cy - 2
            let below = space_below >= min(total, 8) || space_below >= space_above
            int visible = max(min(total, below ? space_below : space_above), 1)
            if selected < scroll do scroll = selected
            if selected >= scroll + visible do scroll = selected - visible + 1
            if scroll > total - visible do scroll = max(total - visible, 0)
            int top = below ? offset.y + cy + 1 : offset.y + cy - visible - 2

            int word_width = 0
            int detail_width = 0
            for r until visible
                if scroll + r >= total do break
                word_width = max(word_width, (int)found[scroll + r].word.size())
                detail_width = max(detail_width, (int)found[scroll + r].detail.size())
            ;
            let count_label = $" {selected + 1}/{total} "
            int inner = 2 + word_width + (detail_width > 0 ? 2 + detail_width : 0)
            inner = max(inner, (int)count_label.size() + 2)
            inner = min(inner, size.x - 2)
            int left = offset.x + cx - 3
            if left + inner + 1 >= offset.x + size.x do left = offset.x + size.x - inner - 2
            left = max(left, offset.x)

            let top_border = ""
            let bottom_border = ""
            for i until inner do top_border += "─"
            for i until inner - (int)count_label.size() - 1 do bottom_border += "─"
            Ncurses::add_col(top, left, $"┌{top_border}┐", 1)
            Ncurses::add_col(top + visible + 1, left, $"└{bottom_border}{count_label}─┘", 1)
            for r until visible
                int index = scroll + r
                int y = top + 1 + r
                Ncurses::add_col(y, left, "│", 1)
                Ncurses::add_col(y, left + inner + 1, "│", 1)
                let line = ""
                if index < total
                    let m = found[index]
                    line = string(1, m.kind) + " " + m.word
                    line += string(word_width - m.word.size(), ' ')
                    if m.detail.size() > 0 do line += $"  {m.detail}"
                ;
                if line.size() > inner do line = line.substr(0, inner)
                line += string(inner - line.size(), ' ')
                let is_selected = index == selected
                Ncurses::add_col(y, left + 1, line, is_selected ? 4 : 0)
                if is_selected || index >= total do continue
                Ncurses::mark_until(y, left + 1, 9, 1)
                int detail_x = 2 + word_width + 2
                if detail_x < inner do Ncurses::mark_until(y, left + 1 + detail_x, 7, inner - detail_x)
            ;
            Ncurses::move_curs(offset + _selector - internal_offset)

            let key = Ncurses::key()
            switch key
            case KEY_BTAB do return
            case '\t'
            case '\n'
                accept_suggestion(prefix, found[selected].word)
                return
            case KEY_UP
            case 16
                selected = selected == 0 ? total - 1 : selected - 1
                break
            case KEY_DOWN
            case 14
                selected = selected + 1 >= total ? 0 : selected + 1
                break
            case KEY_PPAGE dobr selected = max(selected - visible, 0)
            case KEY_NPAGE dobr selected = min(selected + visible, total - 1)
            case '\b'
            case 127
            case KEY_BACKSPACE
                text_editing(TextEdit::RemoveChar)
                selected = 0
                scroll = 0
                break
            default
                if Completion::is_word_char(key) || (completion.is_member && key == ':' && prefix.size() == 0)
                    text_editing(TextEdit::Insert, string(1, key))
                    selected = 0
                    scroll = 0
                    break
                ;
                ungetch(key)
                return
            ;
        ;
    ;
    // Jumps to where the word under the cursor is defined (asks which when there are several)
    fn go_to_definition =>
        select f from LSP::pick_definition(Completion::definitions(&_text, _path, _selector.y, _selector.x))
            // Within the same file only the cursor moves: opening would re-read it and drop unsaved edits
            if CodeParse::canonical(f.file_name) == CodeParse::canonical(_path)
                move_to(f.found_at_line)
                center_on_cursor()
                return
            ;
            open(f.file_name, f.found_at_line)
        ;
    ;
    // Terminal cursor shape (2 block, 5 bar), written directly instead of through a shell
    fn set_cursor_shape int shape =>
        raw printf("\033[%d q", shape); fflush(stdout);
    ;
    fn insert_text string text, Vector *pos, bool suggestions = true =>
        if _text.size() == 0 do _text.add(" ")
        // Typing a closer right before the same closer steps over it (the auto-paired one)
        if text.size() == 1 && (text[0] == ')' || text[0] == ']' || text[0] == '}' || text[0] == '>')
            let line = _text.at(pos->y)
            if pos->x < line.size() && line[pos->x] == text[0]
                try_move(Vector(1, 0), pos)
                return
            ;
        ;
        let output = match text[0]
            '(' => do "()"
            '<' => do "<>"
            '{' => do "{}"
            '[' => do "[]"
            _ => do text
        ;
        insert_snippet(&_text, pos, output)
        try_move(Vector(text.size(), 0), pos)
    ;
    fn remove_ch Vector *pos, bool should_move = false =>
        if should_move
            if pos->x == 0
                if pos->y == 0 || _selections.len() != 0 do return
                text_editing(TextEdit::DeleteLine)
                move(Dir::Up, 1)
                move(Dir::Right, 100000, false)
                if _shared_buffer->size() != 0 && _shared_buffer->at(0).size() > 0
                    text_editing(TextEdit::PasteWord)
                ;
                return
            ;
            try_move(Vector(-1, 0), pos)
        ;
        if _current_mode == Mode::Visual && pos->x == 0 && _text.at(pos->y).size() == 0
            text_editing(TextEdit::DeleteLine)
        ;
        else do remove_char(&_text, pos)
    ;
    fn shift_line Dir dir =>
        if _selections.size() > 0 do return
        text_editing(TextEdit::DeleteLine)
        if dir == Dir::Up do move(Dir::Up, 2)
        text_editing(TextEdit::PasteLine)
    ;
    fn change_case Vector *pos, TextEdit edit =>
        switch edit
        case TextEdit::Upper dobr to_case(&_text, pos, true)
        case TextEdit::Lower dobr to_case(&_text, pos, false)
        ;
    ;
    fn comment_toggle Vector *pos => do commenting(&_text, pos)
    // Handles keys until one needs the rest of the UI (a command other than Nop).
    // A loop rather than calling itself per key, so the stack stays flat while typing
    fn run Mode mode, bool internal_run = false => Command
        _current_mode = mode
        loop
            if internal_run 
                draw(6)
                if _global_size.x != COLS || _global_size.y != LINES
                    _global_size = Vector(COLS,LINES)
                    return Command::Nop
                ;
            ;
            internal_run = true
            let cmd = Command::Nop
            let key = Ncurses::key()
            if key == KEY_F(1) doremi Command::Terminal
            if !run_all(key)
                switch _current_mode
                case Mode::Normal dobr cmd = run_nor(key)
                case Mode::Insert dobr cmd = run_ins(key)
                case Mode::Visual dobr cmd = run_vis(key)
                default do break
                ;
            ;
            if cmd != Command::Nop doremi cmd
        ;
    ;
    extend => editor/[Replace, Search, ViewPort, Yank, Delete, Paste]
    extend => editor/[Space, Visual, Insert, Normal, Base, All, Templates]
    extend => editor/[Move, Undo]
;
