inc => iostream
use => std

struct Option<T>
private
    T _value
    bool _forced_none = true
pub
    fn is_none => bool doremi &_value == nullptr || _forced_none
    fn is_some => bool doremi !is_none()
    fn value_or T value => T doremi is_some() ? _value : value
    // Debug builds stop here on a None, release builds don't check.
    // The defaults are filled in by the caller, so the message has its .ha line
    fn value_unsafe const char *file = __builtin_FILE(), int line = __builtin_LINE() => T
        raw #ifdef HALPPP_DEBUG
        if is_none()
            std::cerr << file << ":" << line << ": value_unsafe() called on a None" << std::endl
            exit(1)
        ;
        raw #endif
        return _value
    ;
    fn to_string => string doremi is_some() ? "Some(" + std::to_string(_value) + ")" : "None"
    fn select_it<Func, ...Args> Func func, Args... args =>
        if is_none() do return
        func(_value, args...)
    ;
    Option => 
        _forced_none = true
    ;
    Option T val =>
        _value = val
        _forced_none = false
    ;
;

fn Some<T> T value => Option<T> doremi Option<T>(value)
fn None<T> => Option<T> doremi Option<T>()
fn None<T> T value => Option<T> doremi Option<T>()
