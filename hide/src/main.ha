inc => vector
get => ncurses, option, bounds, dictionary, json, ngui
get => math, files, stringextensions, list, regex, linq
get => model


fn main =>
    Ncurses::init()
    // ncurses waits a full second after Esc for an escape sequence by default
    set_escdelay(25)
    LGREP::init()
    let model = Model(argc, argv)
    loop
        Ncurses::clearScr()
        model.render()
        if model.run() do break
    ;
    Ncurses::stop()
;

compiler => "&& mkdir -p $HOME/.config/hide"
compiler => "&& cp ../.config/*.json $HOME/.config/hide"
