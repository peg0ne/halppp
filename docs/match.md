# Match

The `match` statement is a powerful control flow feature that allows you to `match` the value of a variable against multiple patterns and execute different code blocks depending on the matching pattern.

## Syntax

```rust
match variable
    pattern_1 => do code_block_1
    pattern_2 => do code_block_2
    ...
    pattern_n =>
        code_block_n
        code_block_n
        code_block_n
    ;
    _ => do default_code_block
;
```

The `match` statement takes an expression `variable` that is matched against one or more patterns. Each pattern is separated by a `=>` symbol, followed by a code block that will be executed if the pattern matches the value of the variable.

The patterns can be any expression, but the most common types are literals (such as `0`, `"hello"`, or `true`), variable names, or wildcards (`_`), which match any value.

The last pattern in the `match` statement is a wildcard pattern (`_`) that matches any value not already matched by the previous patterns. This pattern is optional, unless you [use the result](#using-the-result) of the `match`.

### Example

```rust
let a = 0
match a
    0 => do println("ZERO")
    1 => do println("ONE")
    2 =>
        println("TWO")
        return
    ;
    _ =>
        println("Unknown")
        return
    ;
;
```

This code block shows an example of how to use the `match` statement. Here, we define a variable a with a value of `0`, and we use the `match` statement to match the value of a against multiple patterns.

In this case, the first pattern `0` matches the value of `a`, so the code block do `println("ZERO")` is executed. If the value of a were `1`, the code block do `println("ONE")` would be executed instead. If the value of `a` were `2`, the code block `println("TWO")` would be executed, and the function would return immediately.

If the value of a were anything other than `0`, `1`, or `2`, the last pattern `_` (wildcard) would match, and the code block `println("Unknown")` would be executed.

Note that each code block is terminated with a semicolon ; or by using the inline `do`/`dore`/`dobr`/`doco`/`doremi`. This is optional for the last code block but is required for all other code blocks.

You can also use the result of the match statement, as shown below.

### Using the result

```rust
let a = 0
let b = match a
    0 => do "zero"
    1 => do "one"
    2 =>
        println("TWO")
        "two"
    ;
    _ =>
        println("Unknown")
        "unknown"
    ;
;
//or like this
let b = ""
b = match a
    0 => do "zero"
    1 => do "one"
    2 =>
        println("TWO")
        "two"
    ;
    _ =>
        println("Unknown")
        "unknown"
    ;
;
```

When the result is used (`let x = match`, `x = match` or `return match`) on an enum, every value needs a case. Leave one out and the build stops:

```rust
enum Color
    Red,
    Green,
    Blue,
;

let name = match color
    Color::Red => do "red"
    Color::Green => do "green"
;
// [Match] main.ha:7: missing Color::Blue, add it or a _ case
```

With a case for every value no `_` is needed. Leaving it out means the build also stops when you add a value to the enum later and forget to handle it here. `=|= Color::Red : Color::Green` counts as a case for both values.

A `let x = match` on anything else, like a number, always needs a `_`. A `match` whose result isn't used can leave values out.

The type of `x` in `let x = match` comes from the `_` case, or without a `_` from the first case that is a single line. An enum variable can hold a number that isn't one of its values. Without a `_` to handle it, the program stops with an error.
