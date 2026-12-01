get => Completion
named => LSP
    struct LSPFoundTarget
        string file_name
        int found_at_line
        LSPFoundTarget => do return
        LSPFoundTarget string file_name, int found_at_line =>
            this->file_name = file_name
            this->found_at_line = found_at_line
        ;
    ;
    // Picks one of the places a word is defined: straight away when there is one, from a list otherwise
    fn pick_definition vector<DefinitionSite> sites => Option<LSPFoundTarget>
        if sites.size() == 0 doremi None<LSPFoundTarget>()
        if sites.size() == 1 doremi Some(LSPFoundTarget(sites[0].file, sites[0].line))
        vector<string> labels = {}
        let max_len = 0
        foreach site in sites
            let owner = site.owner.size() > 0 ? $"{site.owner}." : ""
            let label = $"{owner}{site.name}  {site.detail}  {site.file}:{site.line}"
            labels.push_back(label)
            if label.size() > max_len do max_len = label.size()
        ;
        let pos = 0
        let scroll = 0
        loop
            // As many rows as fit, scrolled to keep the selection visible
            int rows = max(min((int)labels.size(), LINES - 2), 1)
            if pos < scroll do scroll = pos
            if pos >= scroll + rows do scroll = pos - rows + 1
            let count = $" {pos + 1}/{labels.size()} "
            Ncurses::box(0, 0, rows + 2, clamp(max_len + 2, COLS/3, COLS))
            for i until rows do Ncurses::add(i + 1, 1, labels[scroll + i])
            Ncurses::add(rows + 1, 2, count)
            Ncurses::mark_until(1 + pos - scroll, 1, 5, clamp(max_len, COLS/3, COLS))
            let key = Ncurses::key()
            switch key
            case '\n' doremi Some(LSPFoundTarget(sites[pos].file, sites[pos].line))
            case 'j'
            case KEY_DOWN dobr pos++
            case 'k'
            case KEY_UP dobr pos--
            default doremi None<LSPFoundTarget>()
            ;
            if pos < 0 do pos = labels.size() - 1
            if pos >= labels.size() do pos = 0
        ;
    ;
    fn try_find_import List<string> text, Vector pos, string lang => Option<LSPFoundTarget>
        if pos.y >= text.len() doremi None<LSPFoundTarget>()
        let line = text.at(pos.y)
        if line.size() == 0 doremi None<LSPFoundTarget>()
        if !String(line).starts_with("get =>") doremi None<LSPFoundTarget>()

        let matches = re(line, R"(([A-z_]*))", 1)
        let matching = ""
        foreach m in matches
            if m.position > pos.x do continue
            if m.reg_match.size() + m.position < pos.x do continue
            matching = m.reg_match
            break;
        ;
            
        let project_files = LGREP::lgrep()
        select home from home_env()
            let dir = $"{home}/.local/lib"
            let unhandled_files = LGREP::lgrep(dir, 0)
            let lib_files = map<string>(unhandled_files).select(x => $"{dir}/{x}")
            project_files = linq::take(project_files).join(lib_files).as_vec()
        ;
        let files = map<string>(project_files)
            .where(x => String(x).ends_with($"{matching}.{lang}"))
        
        if files.size() <= 0 doremi None<LSPFoundTarget>()
        return Option(LSPFoundTarget(files[0], 0))
    ;
;
