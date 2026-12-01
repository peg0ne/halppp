// Undo history is a list of diffs: before each edit `content_change` records the cursor,
// and `checkpoint` compares the text with `_shadow` (the text after the previous edit)
// to store just the lines that changed. Undo puts the old lines back, redo the new ones,
// whatever kind of edit it was.
private fn content_change TextEdit edit =>
    if _edit_depth > 0 do return
    checkpoint()
    _pending_cursor = _selector
;

// Records what changed since the last checkpoint as one undo step
private fn checkpoint =>
    let current = _text.as_vec_ptr()
    // An empty buffer gets a "" line before its first edit: that is not an edit to undo
    if _shadow.size() == 0 && current->size() == 1 && current->at(0).size() == 0
        _shadow.push_back("")
        return
    ;
    int old_size = _shadow.size()
    int new_size = current->size()
    int prefix = 0
    while prefix < old_size && prefix < new_size && _shadow[prefix] == current->at(prefix) do prefix++
    if prefix == old_size && prefix == new_size do return
    int suffix = 0
    while suffix < old_size - prefix && suffix < new_size - prefix && _shadow[old_size - 1 - suffix] == current->at(new_size - 1 - suffix) do suffix++
    let step = UndoStep()
    step.start = prefix
    step.before = vector<string>(_shadow.begin() + prefix, _shadow.begin() + old_size - suffix)
    step.after = vector<string>(current->begin() + prefix, current->begin() + new_size - suffix)
    step.cursor_before = _pending_cursor
    step.cursor_after = _selector
    _undo_history.push_back(step)
    _redo_history.clear()
    _shadow.erase(_shadow.begin() + prefix, _shadow.begin() + old_size - suffix)
    _shadow.insert(_shadow.begin() + prefix, step.after.begin(), step.after.end())
    _pending_cursor = _selector
;

// Replaces `remove` lines at `start` with `lines`, in the text and in the shadow copy
private fn replace_lines int start, int remove, vector<string> lines =>
    let text = _text.as_vec_ptr()
    text->erase(text->begin() + start, text->begin() + start + remove)
    text->insert(text->begin() + start, lines.begin(), lines.end())
    _shadow.erase(_shadow.begin() + start, _shadow.begin() + start + remove)
    _shadow.insert(_shadow.begin() + start, lines.begin(), lines.end())
;

private fn redo => do undo(false)
private fn undo bool is_undo = true =>
    checkpoint()
    let source = is_undo ? &_undo_history : &_redo_history
    let target = is_undo ? &_redo_history : &_undo_history
    if source->size() == 0 do return
    let step = source->back()
    source->pop_back()
    if is_undo do replace_lines(step.start, step.after.size(), step.before)
    else do replace_lines(step.start, step.before.size(), step.after)
    if _text.size() == 0 do _text.add("")
    if _shadow.size() == 0 do _shadow.push_back("")
    _selections.clear()
    _selector = is_undo ? step.cursor_before : step.cursor_after
    _pending_cursor = _selector
    target->push_back(step)
;
