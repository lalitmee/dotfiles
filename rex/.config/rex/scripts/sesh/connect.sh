#!/usr/bin/env zsh

source "${0:A:h}/cli-path.sh" || exit $?
# Connects to a selected Rex session or creates a new Rex session for a directory.
# Usage: connect.sh "<selected_line>"

setopt pipefail

# {{{ select_session
select_session() {
    local client_id="$1" session_id="$2" window_id="$3"
    local attempt result message
    local -a args
    local typing_refusal='Error: The person is typing; try again after a pause; nothing was done.'

    args=(session_id="$session_id")
    [[ -n "$window_id" ]] && args+=(window_id="$window_id")

    # Rex Rune guards navigation for 1.5s after typing, including picker Enter.
    # Try immediately for other clients. Bound sleeps to 3s plus RPC overhead;
    # never retry ambiguous failures (such as a timeout that may have acted).
    for attempt in {1..21}; do
        message="$(rex -C "$client_id" do session.select "${args[@]}" 2>&1)"
        result=$?
        (( result == 0 )) && return 0
        if [[ "$message" != "$typing_refusal" ]] || (( attempt == 21 )); then
            print -ru2 -- "$message"
            return "$result"
        fi
        sleep 0.15 || return $?
    done
}
# }}}

# {{{ connect_selection
connect_selection() {
    local selected="$1" clean target client_json client_id dir name created sid window_id
    [[ -z "$selected" ]] && return 0

    # fzf preserves the hidden target column; gum returns only the label.
    clean="$(print -r -- "$selected" | sed -E $'s/\x1B\\[[0-9;]*m//g')" || return $?
    if [[ "$clean" == *$'\t'* ]]; then
        target="${clean##*$'\t'}"
    else
        target="${clean#* }"
    fi
    [[ -z "$target" ]] && return 0

    # Resolve once, honoring REX_CLIENT and refusing ambiguous app selection.
    # Pin that ID across retries rather than switching to another client.
    client_json="$(rex client inspect --json)" || return $?
    client_id="$(print -r -- "$client_json" | jq -er '.client.client_id | strings | select(length > 0)')" || return $?

    if [[ "$clean" == 🪟* ]]; then
        if [[ "$clean" != *$'\t'* ]]; then
            target="$(rex list --json | jq -er --arg lbl "$target" '[.sessions[]? | select((.label // .session_id) == $lbl)][0].session_id | strings | select(length > 0)')" || return $?
        fi
        select_session "$client_id" "$target"
    else
        dir="${target/#\~/$HOME}"
        if [[ ! -d "$dir" ]]; then
            print -ru2 -- "Not a directory: $dir"
            return 1
        fi
        sid="$(zsh "$HOME/.config/rex/scripts/sesh/find-session-for-directory.sh" "$dir" | awk -F '\t' 'NR == 1 { print $1; exit }')" || return $?
        if [[ -z "$sid" ]]; then
            name="${dir%/}"
            name="${name##*/}"
            [[ -z "$name" ]] && name="root"
            created="$(rex new "$name" -c "$dir" --json)" || return $?
            sid="$(print -r -- "$created" | jq -er '.session_id | strings | select(length > 0)')" || return $?
            # Show the terminal just created, not whichever window the app picks.
            window_id="$(print -r -- "$created" | jq -r '.initial_windows[0].window_id // empty')"
        fi
        # Creation runs once; only displaying the returned session is retried.
        select_session "$client_id" "$sid" "$window_id"
    fi
}
# }}}

connect_selection "$1"
result=$?
if (( result != 0 )); then
    print -ru2 -- 'Could not open the selected Rex session.'
    # Keep a failed floating picker visible; noninteractive callers never wait.
    if [[ -t 0 && -t 2 ]]; then
        read -r '?Press Enter to close…'
    fi
fi
exit "$result"
