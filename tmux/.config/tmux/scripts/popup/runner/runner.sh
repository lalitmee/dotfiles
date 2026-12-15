#!/usr/bin/env -S zsh -i

# -------------------------------------------------------------------
# Prerequisites
# -------------------------------------------------------------------
# This script requires `jq`, `fzf`, and a package manager (`npm` or `yarn`).
# `gum` and `gum_style` are optional and only used for styled messages.
# -------------------------------------------------------------------

# -------------------------------------------------------------------
# Configuration
# -------------------------------------------------------------------

LOG_DIR="$HOME/.local/share/tmux/logs"
LOG_FILE="$LOG_DIR/runner.log"

# -------------------------------------------------------------------
# Helper Functions
# -------------------------------------------------------------------

log_message() {
    mkdir -p "$LOG_DIR" 2>/dev/null || return
    echo "$(date +'%Y-%m-%d %H:%M:%S') - $*" >> "$LOG_FILE" 2>/dev/null || true
}

append_to_path() {
    local dir="$1"

    if [[ -d "$dir" && ":$PATH:" != *":$dir:"* ]]; then
        export PATH="$dir:$PATH"
    fi
}

setup_environment() {
    if [[ -f /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -f /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
    elif [[ -f "$HOME/.linuxbrew/bin/brew" ]]; then
        eval "$("$HOME/.linuxbrew/bin/brew" shellenv)"
    elif [[ -f /home/linuxbrew/.linuxbrew/bin/brew ]]; then
        eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
    fi

    append_to_path "$HOME/.local/bin"
    append_to_path "$HOME/.config/bin"
    append_to_path "$HOME/.fzf/bin"
    append_to_path "$HOME/.local/share/fnm/aliases/default/bin"
    append_to_path "/opt/homebrew/bin"
    append_to_path "/opt/homebrew/sbin"
    append_to_path "/usr/local/bin"
    append_to_path "/usr/local/sbin"
    append_to_path "/home/linuxbrew/.linuxbrew/bin"

    rehash 2>/dev/null || true
}

style_message() {
    local message="$1"

    if command -v gum_style >/dev/null 2>&1; then
        gum_style "$message"
    elif command -v gum >/dev/null 2>&1; then
        echo "$message" | gum style --foreground 39
    else
        echo "$message"
    fi
}

log_command_paths() {
    local cmd
    local resolved

    log_message "PATH=$PATH"

    for cmd in tmux jq fzf gum gum_style node npm yarn fnm; do
        resolved="$(command -v "$cmd" 2>/dev/null || true)"
        log_message "$cmd=${resolved:-missing}"
    done
}

ensure_required_commands() {
    local missing=()
    local cmd
    local -a required=(jq fzf)
    [[ -n "${TMUX:-}" ]] && required+=(tmux)

    for cmd in "${required[@]}"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done

    if (( ${#missing[@]} > 0 )); then
        log_message "missing required commands: ${missing[*]}"
        style_message "Error: Missing required command(s): ${missing[*]}"
        sleep 2
        exit 1
    fi
}

create_command_script() {
    local temp_script
    local current_pane_path_literal
    local command_to_run_literal

    temp_script="$(mktemp /tmp/tmux-runner.XXXXXX)"
    current_pane_path_literal="$(printf "%q" "$current_pane_path")"
    command_to_run_literal="$(printf "%q" "$command_to_run")"

    cat > "$temp_script" <<EOF
[[ -n "\${TMUX:-}" ]] && tmux setw allow-rename off 2>/dev/null
trap 'echo ""; echo "Process interrupted. Press Enter to close the window."; read; exit' INT

current_pane_path=$current_pane_path_literal
command_to_run=$command_to_run_literal

if command -v gum >/dev/null 2>&1; then
    running_label="\$(gum style --foreground '#00AAFF' --bold 'Running:')"
    running_val="\$(gum style --foreground '#FFC600' --bold "\$command_to_run")"
    dir_label="\$(gum style --foreground '#00AAFF' --bold 'Directory:')"
    dir_val="\$(gum style --foreground '#FF9A00' --bold "\$current_pane_path")"
    echo "\${running_label} \${running_val}"
    echo "\${dir_label} \${dir_val}"
    gum style --foreground '#00AAFF' '───────────────────────────────────'
else
    echo "Running: \$command_to_run"
    echo "Directory: \$current_pane_path"
    echo "───────────────────────────────────"
fi

cd -- "\$current_pane_path"
eval "\$command_to_run"
exit_code=\$?

if command -v gum_style >/dev/null 2>&1; then
    if [[ \$exit_code -eq 0 ]]; then
        echo ""
        GUM_STYLE_BORDER_FOREGROUND="#3AD900" GUM_STYLE_FOREGROUND="#3AD900" gum_style "✅ Command completed successfully"
    elif [[ \$exit_code -eq 130 ]]; then
        echo ""
        GUM_STYLE_BORDER_FOREGROUND="#FFC600" GUM_STYLE_FOREGROUND="#FFC600" gum_style "⚠️  Command was interrupted"
    else
        echo ""
        GUM_STYLE_BORDER_FOREGROUND="#FF0000" GUM_STYLE_FOREGROUND="#FF0000" gum_style "❌ Command failed with exit code \$exit_code"
    fi
    echo ""
    gum style --foreground '#FF628C' --bold --italic "Press Ctrl-D or 'exit' to close this window..."
else
    if [[ \$exit_code -eq 0 ]]; then
        echo ""
        echo "✅ Command completed successfully"
    elif [[ \$exit_code -eq 130 ]]; then
        echo ""
        echo "⚠️  Command was interrupted"
    else
        echo ""
        echo "❌ Command failed with exit code \$exit_code"
    fi
    echo ""
    echo "Press Ctrl-D or 'exit' to close this window..."
fi

exec /bin/zsh
EOF

    echo "$temp_script"
}

run_command_in_current_window() {
    local temp_script="$1"

    log_message "reusing runner window for command: $command_to_run"
    tmux rename-window "$clean_name" 2>/dev/null || true
    exec /bin/zsh "$temp_script"
}

run_command_in_new_window() {
    local temp_script="$1"
    local temp_script_literal

    temp_script_literal="$(printf "%q" "$temp_script")"
    log_message "spawning command window: $clean_name"
    if [[ -n "${TMUX:-}" ]]; then
        tmux new-window -n "$clean_name" -c "$current_pane_path" /bin/zsh -lic "exec /bin/zsh $temp_script_literal"
    elif [[ -n "${REX_BLOCK:-}" ]]; then
        zsh "$HOME/.config/rex/scripts/sesh/new-tab.sh" "$clean_name" -c "$current_pane_path" -- /bin/zsh "$temp_script"
    else
        exec /bin/zsh "$temp_script"
    fi
}

resolve_current_pane_path() {
    local source_pane_id="$1"
    local explicit_path="$2"
    local resolved_path=""

    if [[ -n "$explicit_path" ]]; then
        resolved_path="$explicit_path"
    elif [[ -n "${TMUX:-}" && -n "$source_pane_id" ]]; then
        resolved_path="$(tmux display-message -p -t "$source_pane_id" '#{pane_current_path}' 2>/dev/null || true)"
    elif [[ -n "${TMUX:-}" ]]; then
        resolved_path="$(tmux display-message -p '#{pane_current_path}' 2>/dev/null || pwd)"
    else
        resolved_path="${REX_TARGET_DIR:-$PWD}"
    fi

    print -r -- "$resolved_path"
}

# -------------------------------------------------------------------
# Script Logic
# -------------------------------------------------------------------

setup_environment

# If running in the background (no TTY), auto-spawn in a new interactive window
if [[ ! -t 0 ]]; then
    if [[ -n "${TMUX:-}" ]]; then
        exec tmux new-window -n runner -c "${2:-$PWD}" -e RUNNER_REUSE_WINDOW=1 "${0:A}" "$1" "${2:-$PWD}"
    elif [[ -n "${REX_BLOCK:-}" ]]; then
        exec zsh "$HOME/.config/rex/scripts/sesh/new-tab.sh" runner -c "${2:-${REX_TARGET_DIR:-$PWD}}" -- /bin/zsh -c "RUNNER_REUSE_WINDOW=1 exec ${(q)0:A} ${(q)1} ${(q)2:-${REX_TARGET_DIR:-$PWD}}"
    fi
fi

log_message "launch mode reuse=${RUNNER_REUSE_WINDOW:-0}"
log_command_paths

if [[ -z "${TMUX:-}" && -z "${REX_BLOCK:-}" ]]; then
    style_message "❌ Error: This script must be run inside a tmux or rex session."
    exit 1
fi

ensure_required_commands

source_pane_id=""
explicit_path=""

if [[ $# -ge 2 ]]; then
    source_pane_id="$1"
    explicit_path="$2"
elif [[ $# -eq 1 ]]; then
    if [[ "$1" == %* ]]; then
        source_pane_id="$1"
    else
        explicit_path="$1"
    fi
fi

current_pane_path="$(resolve_current_pane_path "$source_pane_id" "$explicit_path")"
package_json_path="$current_pane_path/package.json"

log_message "source_pane_id=${source_pane_id:-unset}"
log_message "resolved current_pane_path=$current_pane_path"

if [[ ! -f "$package_json_path" ]]; then
    log_message "package.json not found in $current_pane_path"
    style_message "❌ Error: package.json not found in $current_pane_path"
    sleep 2
    exit 1
fi
export package_json_path current_pane_path

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/functions.sh"

available_scripts="$(get_all_scripts)"

if [[ -z "$available_scripts" ]]; then
    log_message "no supported package manager found"
    style_message "❌ Error: npm or yarn not found in PATH"
    sleep 2
    exit 1
fi

selection=$(print -r -- "$available_scripts" | fzf --bind="change:first" --prompt="Select a script to run > " --height="100%" --layout=reverse --print-query)

if [[ -z $selection ]]; then
    log_message "selection cancelled"
    exit 0
fi

query=$(echo "$selection" | head -n 1)
command_to_run=$(echo "$selection" | tail -n 1)

if [[ -z $command_to_run && -n $query ]]; then
    command_to_run=$query
fi

if [[ -z "$command_to_run" ]]; then
    log_message "empty command selection"
    exit 0
fi

clean_name="${command_to_run// /-}"

log_message "selected command: $command_to_run"
temp_script="$(create_command_script)"

if [[ "$RUNNER_REUSE_WINDOW" == "1" ]]; then
    run_command_in_current_window "$temp_script"
else
    run_command_in_new_window "$temp_script"
fi
# -------------------------------------------------------------------
