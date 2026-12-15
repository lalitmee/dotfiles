#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Creates a Rex tab and makes the app show it.
#
# `rex window new` only sets the session's active window on the server, so a tab
# created this way stays invisible to a person looking at the app. This wraps it
# with the client switch.
#
# Usage: new-tab.sh LABEL [-c DIR] [-s SESSION] [-- COMMAND...]
# Every argument is passed straight to `rex window new`.

setopt pipefail

# Split at the `--` that separates Rex options from the command to run, so
# --json lands in the options rather than becoming an argument of that command.
rex_args=()
command_args=()
seen_separator=false
for arg in "$@"; do
    if $seen_separator; then
        command_args+=("$arg")
    elif [[ "$arg" == "--" ]]; then
        seen_separator=true
    else
        rex_args+=("$arg")
    fi
done

rex_args+=(--json)
if (( ${#command_args} )); then
    rex_args+=(--)
    rex_args+=("${command_args[@]}")
fi

# stderr is left alone so Rex's own failure message reaches the caller.
created="$(rex window new "${rex_args[@]}")" || exit $?
window_id="$(print -r -- "$created" | jq -er '.window_id | strings | select(length > 0)' 2>/dev/null)" || exit 0

# `window new` does not report the session, and the active session may not be
# the one in the caller's environment, so ask the window itself.
session_id="$(rex window inspect "$window_id" --json 2>/dev/null |
    jq -er '.session_id | strings | select(length > 0)' 2>/dev/null)" || exit 0

exec zsh "${0:A:h}/activate.sh" "$session_id" "$window_id"
