#!/usr/bin/env zsh
# Connects to a selected Rex session or creates a new Rex session for a directory.
# Usage: connect.sh "<selected_line>"

selected="$1"
[[ -z "$selected" ]] && exit 0

# Strip ANSI escape codes
clean="$(print -r -- "$selected" | sed -E $'s/\x1B\\[[0-9;]*m//g')"
if [[ "$clean" == *$'\t'* ]]; then
    target="${clean##*$'\t'}"
else
    target="${clean#* }"
fi
[[ -z "$target" ]] && exit 0

if [[ "$clean" == 🪟* ]]; then
    if [[ "$clean" != *$'\t'* ]]; then
        target="$(rex list --json 2>/dev/null | jq -r --arg lbl "$target" '.sessions[]? | select((.label // .session_id) == $lbl) | .session_id' | head -n1)"
    fi
    [[ -n "$target" ]] && rex do session.select session_id="$target" 2>/dev/null || true
else
    dir="${target/#\~/$HOME}"
    [[ -d "$dir" ]] || exit 0
    name="${dir##*/}"
    [[ -z "$name" ]] && name="root"
    sid="$(rex new "$name" -c "$dir" --json 2>/dev/null | jq -r '.session_id // empty')"
    [[ -n "$sid" ]] && rex do session.select session_id="$sid" 2>/dev/null || true
fi
