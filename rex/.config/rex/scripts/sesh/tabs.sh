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
            printf "\033[36m%-*s\033[0m  #%-2s  %s\t%s\n", max_len, sess[i], num[i], lbl[i], ids[i]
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
wid="${selected##*$'\t'}"
[[ -n "$wid" ]] && rex do window.select window_id="$wid" 2>/dev/null || true
