#!/usr/bin/env zsh
set -e

pane_id=$1
window_mode=${2:-}
if [[ "$window_mode" == --window ]]; then
    keep_result_visible() {
        local exit_status=$?
        trap - EXIT
        (( exit_status != 0 )) || return
        print
        print "Chat rename stopped (exit $exit_status)."
        print "Press Ctrl-D or 'exit' to close this window..."
        exec "${SHELL:-/bin/zsh}" -i
    }
    trap keep_result_visible EXIT
fi

notify() {
    print -r -- "$1"
    if [[ -n "${TMUX:-}" ]]; then
        tmux display-message "$1" || true
    fi
}

if [[ -n "${TMUX:-}" ]]; then
    window_id=$(tmux display-message -p -t "$pane_id" '#{window_id}')
    directory=$(tmux display-message -p -t "$pane_id" '#{pane_current_path}')
    pane_command=$(tmux display-message -p -t "$pane_id" '#{pane_current_command}')
elif [[ -n "${REX_BLOCK:-}" ]]; then
    target_block="${pane_id:-${REX_TARGET_BLOCK:-$REX_BLOCK}}"
    window_id=$(rex block inspect "$target_block" --json 2>/dev/null | jq -r '.block.window_id // empty')
    directory="${REX_TARGET_DIR:-$(rex block call -b "$target_block" process '{}' 2>/dev/null | jq -r '.foreground.cwd // .child.cwd // empty')}"
    pane_command=$(rex block call -b "$target_block" process '{}' 2>/dev/null | jq -r '(.foreground.argv0 // .foreground.name // "") | split("/") | last')
fi
if [[ -z "$window_id" || -z "$directory" ]]; then
    notify 'Chat rename: could not identify the originating window'
    exit 1
fi

case "$pane_command" in
    opencode) provider=opencode ;;
    codex) provider=codex ;;
    pi) provider=pi ;;
    claude) provider=claude ;;
    agy) provider=agy ;;
    *)
        provider=$(gum choose --header='Select the agent running in this pane' opencode codex pi claude agy) || {
            notify 'Chat rename cancelled.'
            exit 0
        }
        ;;
esac

if [[ "$provider" == agy ]]; then
    prompt=$(gum write --header='Describe this chat briefly; this text is sent to the naming model' --placeholder='Task description...' --width=0 --height=5 --char-limit=0) || {
        notify 'Chat rename cancelled.'
        exit 0
    }
else
    adapter="${0:A:h}/chat-sessions.py"
    notify "Loading $provider sessions..."
    sessions=$(gum spin --spinner dot --title="Loading $provider sessions..." --show-stdout -- python3 "$adapter" list "$provider" "$directory") || {
        notify "Chat rename: session access unavailable for $provider"
        exit 1
    }
    choices=$(print -r -- "$sessions" | jq -r '.[] | [.id, (.title | gsub("[\\u0000-\\u001f\\u007f]"; ""))] | @tsv') || exit 1
    [[ -n "$choices" ]] || {
        notify "Chat rename: no $provider sessions found for this directory"
        exit 1
    }
    selected=$(print -r -- "$choices" | gum filter --header='Select a chat; its first prompt is sent to the naming model' --placeholder='Search sessions...') || {
        notify 'Chat rename cancelled.'
        exit 0
    }
    session_id=${selected%%$'\t'*}
    [[ -n "$session_id" ]] || exit 0
    prompt_json=$(gum spin --spinner dot --title="Reading selected $provider prompt..." --show-stdout -- python3 "$adapter" prompt "$provider" "$directory" "$session_id") || {
        notify "Chat rename: could not read the selected $provider prompt"
        exit 1
    }
    prompt=$(print -r -- "$prompt_json" | jq -er 'select(type == "string")') || exit 1
fi

[[ -n ${prompt//[[:space:]]/} ]] || {
    notify 'Chat rename: no prompt or description available'
    exit 1
}

naming_prompt="Return ONLY a lowercase, hyphen-separated window name of 2 or 3 English words using a-z and 0-9 only. No explanation. Chat's first user prompt: $prompt"
for namer in opencode codex pi agy; do
    command -v "$namer" >/dev/null 2>&1 || continue
    case "$namer" in
        opencode) naming_command=(opencode run --model openai/gpt-6-luna#high --agent plan "$naming_prompt") ;;
        codex) naming_command=(codex exec --ephemeral --sandbox read-only --model gpt-6-luna --config 'model_reasoning_effort="high"' "$naming_prompt") ;;
        pi) naming_command=(pi --model openai/gpt-6-luna:high --no-session --no-tools --no-extensions --print "$naming_prompt") ;;
        agy) naming_command=(agy --mode plan --model gemini-3.8-flash-medium --effort medium "--print=$naming_prompt") ;;
    esac
    response=$(gum spin --spinner dot --title="Naming with $namer..." --show-stdout -- timeout --kill-after=1s 20s "${naming_command[@]}") || continue
    slug=$(print -r -- "$response" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')
    words=(${(s:-:)slug})
    if [[ ${#words} -ge 2 && ${#words} -le 3 && ${#slug} -le 48 ]]; then
        # The pane may have moved or closed while the naming backend was running.
        if [[ -n "${TMUX:-}" ]]; then
            current_window=$(tmux display-message -p -t "$pane_id" '#{window_id}' 2>/dev/null) || current_window=''
            if [[ "$current_window" != "$window_id" ]]; then
                notify 'Chat rename: original window is no longer available'
                exit 1
            fi
            tmux rename-window -t "$window_id" "$slug"
        elif [[ -n "${REX_BLOCK:-}" ]]; then
            current_window=$(rex block inspect "$target_block" --json 2>/dev/null | jq -r '.block.window_id // empty') || current_window=''
            if [[ "$current_window" != "$window_id" ]]; then
                notify 'Chat rename: original window is no longer available'
                exit 1
            fi
            rex window rename "$window_id" "$slug"
        fi
        notify "Chat renamed to $slug via $namer"
        exit 0
    fi
done

notify 'Chat rename: naming failed; window name unchanged'
exit 1
