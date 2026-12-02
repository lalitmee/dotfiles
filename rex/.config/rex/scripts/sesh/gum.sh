#!/usr/bin/env zsh
# Launches the gum-based sesh-style session picker for Rex.

script_dir="${0:A:h}"

selected="$(
    "$script_dir/list.sh" all | cut -f1 | gum filter \
        --limit 1 \
        --no-sort \
        --fuzzy \
        --no-show-help \
        --placeholder 'Pick a rex sesh' \
        --height 40 \
        --prompt='⚡ ' \
        --timeout=30s \
        --indicator.foreground="#00AAFF" \
        --match.foreground="#FFC600" \
        --text.foreground="#FFFFFF" \
        --prompt.foreground="#3AD900" \
        --placeholder.foreground="#8fbfdc" \
        --cursor-text.foreground="#FFC600" \
        --cursor-text.background="#0050A4"
)"

"$script_dir/connect.sh" "$selected"
