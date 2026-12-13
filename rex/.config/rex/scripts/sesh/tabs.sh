#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Fuzzy-searches all tabs (windows) across all Rex sessions and selects the picked one.

style_lib="$HOME/.config/tmux/scripts/lib/popup-style.sh"
if [[ -f "$style_lib" ]]; then
    source "$style_lib"
fi

window_command() {
    local block_id="$1"
    local process=""
    local command=""

    [[ -z "$block_id" ]] && return 0
    process="$(rex block call -b "$block_id" process 2>/dev/null)"
    command="$(print -r -- "$process" | jq -r '
        if (.foreground // null) == null then
            "idle"
        elif (.foreground.script // "") != "" then
            (.foreground.script | split("/") | last)
        elif (.foreground.name // "") != "" then
            .foreground.name
        elif (.foreground.argv0 // "") != "" then
            (.foreground.argv0 | split("/") | last)
        else
            "unknown"
        end
    ' 2>/dev/null)"

    [[ -n "$command" && "$command" != "null" ]] && print -r -- "$command" || print -r -- "unknown"
}

window_rows() {
    local session_id session_label window_id window_label focused_block_id command

    rex list --json 2>/dev/null | jq -r '.sessions[]? | [.session_id, (.label // .session_id)] | @tsv' |
        while IFS=$'\t' read -r session_id session_label; do
            rex session inspect "$session_id" --json 2>/dev/null |
                jq -r --arg session_label "$session_label" '
                    (.windows // []) | to_entries[] |
                    [
                        $session_label,
                        (.key + 1),
                        .value.window_id,
                        (.value.label // "unnamed window"),
                        (.value.focused_block_id // "")
                    ] | @tsv
                ' 2>/dev/null
        done |
        while IFS=$'\t' read -r session_label window_number window_id window_label focused_block_id; do
            command="$(window_command "$focused_block_id")"
            printf '%s\t%s\t%s\t%s\t%s\n' "$session_label" "$window_number" "$window_id" "$window_label" "$command"
        done |
        awk -F '\t' '
            {
                n++
                sess[n] = $1
                num[n] = $2
                win[n] = $3
                label[n] = $4
                command[n] = $5
                if (length($1) > max_len) max_len = length($1)
                if (length($4) > max_label) max_label = length($4)
            }
            END {
                printf "%-*s  %2s  %-*s  %s\n", max_len, "SESSION", "#", max_label, "WINDOW", "COMMAND"
                for (i = 1; i <= n; i++) {
                    printf "\033[36m%-*s\033[0m  %2s  %-*s  ·  %s\t%s\t%s\n", max_len, sess[i], num[i], max_label, label[i], command[i], sess[i], win[i]
                }
            }'
}

selected="$(
    window_rows | fzf --bind="change:first" \
        --height 100% \
        --header-lines=1 \
        --no-sort \
        --ansi \
        --delimiter=$'\t' \
        --with-nth=1 \
        --border-label ' rex tabs ' \
        --prompt '🪟  ' \
        --bind 'tab:down,btab:up' \
        "${popup_fzf_colors[@]}"
)"

[[ -z "$selected" ]] && exit 0
rest="${selected#*$'\t'}"
sess_label="${rest%%$'\t'*}"
wid="${rest##*$'\t'}"
sid="$(rex list --json 2>/dev/null | jq -r --arg lbl "$sess_label" '.sessions[]? | select((.label // .session_id) == $lbl) | .session_id' | head -n1)"
[[ -n "$sid" && -n "$wid" ]] && rex do session.select session_id="$sid" window_id="$wid" 2>/dev/null || true
