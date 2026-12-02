#!/usr/bin/env zsh
# Launches the fzf-based sesh-style session picker for Rex.

script_dir="${0:A:h}"
style_lib="$HOME/.config/tmux/scripts/lib/popup-style.sh"
if [[ -f "$style_lib" ]]; then
    source "$style_lib"
fi

header="ctrl-a:all  ctrl-s:sessions  ctrl-x:zoxide  ctrl-f:find  ctrl-d:close"
if typeset -f popup_hints &>/dev/null; then
    header="$(popup_hints '^a:all' '^s:sessions' '^x:zoxide' '^f:find' '^d:close')"
fi

selected="$(
    "$script_dir/list.sh" all | fzf --bind="change:first" \
        --height 100% \
        --no-sort \
        --ansi \
        --delimiter=$'\t' \
        --with-nth=1 \
        --border-label ' rex sesh ' \
        --prompt '⚡  ' \
        --header "$header" \
        --bind 'tab:down,btab:up' \
        --bind "ctrl-a:change-prompt(⚡  )+reload($script_dir/list.sh all)" \
        --bind "ctrl-s:change-prompt(🪟  )+reload($script_dir/list.sh sessions)" \
        --bind "ctrl-x:change-prompt(📁  )+reload($script_dir/list.sh zoxide)" \
        --bind "ctrl-f:change-prompt(🔎  )+reload($script_dir/list.sh find)" \
        --bind "ctrl-d:execute(rex do session.close session_id={2} 2>/dev/null)+change-prompt(⚡  )+reload($script_dir/list.sh all)" \
        "${popup_fzf_colors[@]}"
)"

"$script_dir/connect.sh" "$selected"
