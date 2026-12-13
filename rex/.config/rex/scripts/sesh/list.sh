#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Lists Rex sessions and/or directories for the Rex sesh-style picker.
# Usage: list.sh [all|sessions|zoxide|find]

mode="${1:-all}"

list_sessions() {
    rex list --json 2>/dev/null | jq -r '.sessions[]? | "🪟 \u001b[36m\(.label // .session_id)\u001b[0m\t\(.session_id)"' 2>/dev/null
}

list_zoxide() {
    if command -v zoxide &>/dev/null; then
        zoxide query -l 2>/dev/null | while IFS= read -r dir; do
            [[ -n "$dir" ]] && printf '📁 \033[33m%s\033[0m\t%s\n' "${dir/#$HOME/~}" "$dir"
        done
    fi
}

list_find() {
    if command -v fd &>/dev/null; then
        local exclude=()
        if [[ "$OSTYPE" == "darwin"* ]]; then
            exclude=(-E .Trash)
        else
            exclude=(-E .cache -E .local)
        fi
        fd -H -d 2 -t d "${exclude[@]}" . ~ 2>/dev/null | while IFS= read -r dir; do
            [[ -n "$dir" ]] && printf '🔎 \033[34m%s\033[0m\t%s\n' "${dir/#$HOME/~}" "$dir"
        done
    else
        find ~ -maxdepth 2 -type d 2>/dev/null | while IFS= read -r dir; do
            [[ -n "$dir" ]] && printf '🔎 \033[34m%s\033[0m\t%s\n' "${dir/#$HOME/~}" "$dir"
        done
    fi
}

case "$mode" in
    sessions) list_sessions ;;
    zoxide)   list_zoxide ;;
    find)     list_find ;;
    all|*)
        list_sessions
        list_zoxide
        ;;
esac
