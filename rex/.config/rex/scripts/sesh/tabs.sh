#!/usr/bin/env zsh
# Fuzzy-searches all tabs (windows) across all Rex sessions and selects the picked one.

style_lib="$HOME/.config/tmux/scripts/lib/popup-style.sh"
if [[ -f "$style_lib" ]]; then
    source "$style_lib"
fi

selected="$(
    rex window ls -A --short=false 2>/dev/null | awk 'NR > 1 && NF >= 4 {
        n++
        sess[n] = $1
        if (length($1) > max_len) max_len = length($1)
        num[n] = $2
        if ($NF == "*") {
            ids[n] = $(NF-2)
            label_end = NF - 3
        } else {
            ids[n] = $(NF-1)
            label_end = NF - 2
        }
        label = ""
        for (i = 3; i <= label_end; i++) {
            label = (label == "" ? $i : label " " $i)
        }
        lbl[n] = label
    }
    END {
        for (i = 1; i <= n; i++) {
            printf "\033[36m%-*s\033[0m  #%-2s  %s\t%s\t%s\n", max_len, sess[i], num[i], lbl[i], sess[i], ids[i]
        }
    }' | fzf --bind="change:first" \
        --height 100% \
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
