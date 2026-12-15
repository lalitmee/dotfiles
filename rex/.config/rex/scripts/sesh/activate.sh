#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Makes a window the one the Rex app shows.
#
# Creating a window only changes the session's active window on the server. The
# app keeps showing the tab it already had until it is told to switch, so a
# script that creates a tab has to call this afterwards.
#
# Usage: activate.sh SESSION_ID [WINDOW_ID]
#        WINDOW_ID defaults to the session's active window.

setopt pipefail

# The same schedule as M.RETRY_DELAYS_MS in lib/activate.lua.
retry_delays=(0 0.15 0.15)

# {{{ is_transient
# A refusal the app may not repeat on the next attempt. Selecting the same
# window twice changes nothing, so retrying is safe.
is_transient() {
    local message="$1" code
    for code in refused timeout client_unavailable; do
        [[ "$message" == *"$code"* ]] && return 0
    done
    return 1
}
# }}}

# {{{ activate
activate() {
    local session_id="$1" window_id="$2" client_id="$3"
    local delay result message
    local -a args
    args=(session_id="$session_id")
    [[ -n "$window_id" ]] && args+=(window_id="$window_id")

    for delay in "$retry_delays[@]"; do
        (( delay > 0 )) && sleep "$delay"
        message="$(rex -C "$client_id" do session.select "${args[@]}" 2>&1)"
        result=$?
        (( result == 0 )) && return 0
        # A client that cannot do this will not manage it on the next attempt.
        if [[ "$message" == *not_supported* || "$message" == *'unknown method'* ]]; then
            break
        fi
        # Anything else fails the same way next time, so report it now.
        is_transient "$message" || break
    done
    print -ru2 -- "$message"
    return "$result"
}
# }}}

session_id="$1"
window_id="$2"
[[ -z "$session_id" ]] && exit 0

# No app is connected, so there is nothing to show the window in.
client_json="$(rex client inspect --json 2>/dev/null)" || exit 0
client_id="$(print -r -- "$client_json" | jq -er '.client.client_id | strings | select(length > 0)' 2>/dev/null)" ||
    exit 0

if [[ -z "$window_id" ]]; then
    window_id="$(rex session inspect "$session_id" --json 2>/dev/null |
        jq -er '.active_window_id // empty' 2>/dev/null)" || exit 0
fi

activate "$session_id" "$window_id" "$client_id"
