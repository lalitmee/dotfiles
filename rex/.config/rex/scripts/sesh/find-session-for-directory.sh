#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Print the first Rex session with a pane currently working in the given directory.

setopt pipefail

target_dir="${1:A}"
[[ -d "$target_dir" ]] || exit 0

rex ls --json 2>/dev/null |
    jq -r '.sessions[]? | [.session_id, (.label // .session_id)] | @tsv' |
    while IFS=$'\t' read -r session_id session_label; do
        [[ -n "$session_id" ]] || continue
        rex session inspect "$session_id" --json 2>/dev/null |
            jq -r '[.. | objects | .block_id? // empty] | unique[]' 2>/dev/null |
            while IFS= read -r block_id; do
                [[ -n "$block_id" ]] || continue
                process="$(rex block call -b "$block_id" process 2>/dev/null)" || continue
                pane_dir="$(print -r -- "$process" | jq -r '.foreground.cwd // .child.cwd // .home // empty' 2>/dev/null)"
                [[ -n "$pane_dir" && -d "$pane_dir" ]] || continue
                pane_dir="${pane_dir:A}"
                if [[ "$pane_dir" == "$target_dir" ]]; then
                    printf '%s\t%s\n' "$session_id" "$session_label"
                    exit 0
                fi
            done
    done
