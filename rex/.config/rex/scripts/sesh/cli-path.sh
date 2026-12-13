#!/usr/bin/env zsh
# Preserve the installed CLI (including rex-rune setups); fall back to Rex.app.
# {{{ ensure_rex_cli
ensure_rex_cli() {
    command -v rex &>/dev/null && return 0
    local candidate
    for candidate in "$HOME/Applications/Rex.app" "/Applications/Rex.app"; do
        candidate="$candidate/Contents/Helpers/Rex Server.rex/Contents/MacOS"
        if [[ -x "$candidate/rex" ]]; then
            export PATH="$candidate:$PATH"
            return 0
        fi
    done
    print -ru2 -- 'Rex CLI unavailable: install rex or restore its PATH entry.'
    return 127
}
# }}}
ensure_rex_cli || exit $?
# When executed rather than sourced, act as the portable CLI entry point.
if [[ "$ZSH_EVAL_CONTEXT" == "toplevel" ]]; then
    exec rex "$@"
fi
