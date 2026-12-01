private fn content_change TextEdit edit => 
    _undo_history.push_back(UndoEntry(_text.at(_selector.y), (int)edit, _selector.y, _selector.x))
    sort_selections()
    foreach selection in _selections
        _undo_history.push_back(UndoEntry(_text.at(selection.y), (int)edit, selection.y, selection.x))
    ;
;

private fn redo => do undo(false)
private fn undo bool is_undo = true =>
    let source = is_undo ? &_undo_history : &_redo_history
    let target = is_undo ? &_redo_history : &_undo_history
    if source->size() == 0 do return
    let u = source->back()
    source->pop_back()
    target->push_back(u)
    undo_handler(u.text, (TextEdit)u.type, Vector(u.posx, u.posy), is_undo)
;

private fn undo_handler string text, TextEdit type, Vector pos, bool is_undo =>
    _selector = pos
    switch type
    case TextEdit::PasteLine
        if !is_undo dobr _text.insert(pos.y+1, text)
        _text.remove(pos.y+1)
        break
    case TextEdit::DeleteLine
        if is_undo dobr _text.insert(pos.y, text)
        _text.remove(pos.y)
        break
    case TextEdit::InsertNl
        if is_undo
            _text.set(pos.y, text)
            _text.remove(pos.y + 1)
        ;
        else do insert_nl(&_selector, 0)
        break
    default dobr _text.set(pos.y, text)
    ;
;