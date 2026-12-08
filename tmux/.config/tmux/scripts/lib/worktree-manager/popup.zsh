#!/usr/bin/env zsh

# Gum-backed popup surface for worktree actions. Invoked as
# `worktree-manager.sh __action <checkout|rename|remove> <repo> <path>`,
# normally inside `tmux display-popup -E`. Reuses the action functions in
# actions.zsh; only the confirmation/input/result layer is gum-styled.

typeset -g WM_ACCENT="#00AAFF"
typeset -g WM_HIGHLIGHT="#FFC600"
typeset -g WM_SUCCESS="#5fff00"
typeset -g WM_ERROR="#d70000"
typeset -g WM_SELECT_BG="#185294"
# Cobalt2 popup chrome (tmux/.config/tmux/themes/cobalt2.conf popup-style / popup-border-style).
typeset -g WM_BORDER="#00AAFF"
typeset -g WM_SURFACE="#193549"
typeset -g WM_SPINNER="#967EFB"

# Gate on stdin only: gum input is captured via $(...) so stdout is a pipe,
# but the TUI still renders to the tty and the value goes to stdout.
_worktree_popup_gum() {
    command -v gum >/dev/null 2>&1 && [[ -t 0 ]]
}

worktree_manager_terminal_geometry() {
    emulate -L zsh
    local cols=0 lines=0 geom
    if [[ -n "${TMUX:-}" ]]; then
        geom=$(tmux display-message -p '#{pane_width} #{pane_height}' 2>/dev/null)
        cols="${geom%% *}"
        lines="${geom##* }"
    else
        # Rex can launch shells with stale COLUMNS/LINES; ask the active PTY.
        geom=$(stty size </dev/tty 2>/dev/null)
        if [[ "$geom" == *' '* ]]; then
            lines="${geom%% *}"
            cols="${geom##* }"
        fi
    fi
    (( cols > 0 )) || cols=$(tput cols 2>/dev/null) || cols=${COLUMNS:-80}
    (( lines > 0 )) || lines=$(tput lines 2>/dev/null) || lines=${LINES:-24}
    (( cols > 0 )) || cols=80
    (( lines > 0 )) || lines=24
    print -r -- "$cols $lines"
}

# Centered scan UI: cobalt2 purple spinner, yellow label, blue rounded border.
worktree_manager_run_scan_spinner() {
    emulate -L zsh
    local title="$1"; shift
    local cols lines box_width box_height pad_top margin_h geometry rc=0

    if ! _worktree_popup_gum; then
        "$@" || return $?
        return 0
    fi

    geometry="$(worktree_manager_terminal_geometry)"
    cols="${geometry%% *}"
    lines="${geometry##* }"
    (( cols > 0 )) || cols=${COLUMNS:-80}
    (( lines > 0 )) || lines=${LINES:-24}

    local msg_len=$(( ${#title} + 2 ))
    box_width=$(( msg_len + 8 ))
    (( box_width < 72 )) && box_width=72
    (( box_width > cols - 4 )) && box_width=$(( cols - 4 ))
    (( box_width < 20 )) && box_width=20

    box_height=5
    pad_top=0
    (( lines > box_height )) && pad_top=$(( (lines - box_height) / 2 ))
    margin_h=0
    (( cols > box_width )) && margin_h=$(( (cols - box_width) / 2 ))

    local spin_r=$(( 16#${WM_SPINNER[2,3]} ))
    local spin_g=$(( 16#${WM_SPINNER[4,5]} ))
    local spin_b=$(( 16#${WM_SPINNER[6,7]} ))
    local surf_r=$(( 16#${WM_SURFACE[2,3]} ))
    local surf_g=$(( 16#${WM_SURFACE[4,5]} ))
    local surf_b=$(( 16#${WM_SURFACE[6,7]} ))
    local hl_r=$(( 16#${WM_HIGHLIGHT[2,3]} ))
    local hl_g=$(( 16#${WM_HIGHLIGHT[4,5]} ))
    local hl_b=$(( 16#${WM_HIGHLIGHT[6,7]} ))

    local spin_start=$'\033[38;2;'"${spin_r};${spin_g};${spin_b};48;2;${surf_r};${surf_g};${surf_b}m"
    local spin_end=$'\033[38;2;'"${hl_r};${hl_g};${hl_b};48;2;${surf_r};${surf_g};${surf_b}m"

    local template
    template="$(CLICOLOR_FORCE=1 gum style \
        --border rounded \
        --border-foreground "$WM_BORDER" \
        --border-background "$WM_SURFACE" \
        --background "$WM_SURFACE" \
        --foreground "$WM_HIGHLIGHT" \
        --padding '1 2' \
        --margin "${pad_top} 0 0 ${margin_h}" \
        --width "$box_width" \
        --align center \
        $'\u2800 '"$title")" || {
        "$@" || return $?
        return 0
    }

    local -a frames=( '⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏' )
    local -a rendered_frames=()
    local f
    local placeholder=$'\u2800'
    for f in "${frames[@]}"; do
        rendered_frames+=( "${template//${placeholder}/${spin_start}${f}${spin_end}}" )
    done

    local num_frames=${#rendered_frames}
    local frame_idx=1

    [[ -t 1 ]] && print -n -- $'\033[2J\033[H\033[?25l'"${rendered_frames[1]}"

    "$@" &
    local cmd_pid=$!

    trap 'kill -TERM '"$cmd_pid"' 2>/dev/null; [[ -t 1 ]] && print -n -- $'\''\033[?25h\033[2J\033[H'\''; return 130' INT TERM HUP

    while kill -0 "$cmd_pid" 2>/dev/null; do
        sleep 0.08
        kill -0 "$cmd_pid" 2>/dev/null || break
        (( frame_idx = (frame_idx % num_frames) + 1 ))
        [[ -t 1 ]] && print -n -- $'\033[H'"${rendered_frames[frame_idx]}"
    done

    wait "$cmd_pid" 2>/dev/null
    rc=$?

    trap - INT TERM HUP
    [[ -t 1 ]] && print -n -- $'\033[?25h\033[2J\033[H'
    return $rc
}

# Blocking notice surface. `__notice` runs inside a tmux popup; callers outside
# tmux fall back to the same text-and-key interaction in the current pane.
worktree_notice() {
    emulate -L zsh
    local level="$1" message="$2" color="$WM_ACCENT" geometry frame_width
    case "$level" in
        error) color="$WM_ERROR" ;;
        warning) color="$WM_HIGHLIGHT" ;;
        success) color="$WM_SUCCESS" ;;
    esac
    if _worktree_popup_gum; then
        geometry="$(worktree_manager_terminal_geometry)"
        frame_width=$(( ${geometry%% *} - 4 ))
        (( frame_width < 20 )) && frame_width=20
        gum style --border rounded --border-foreground "$color" \
            --foreground "$color" --padding '1 2' --width "$frame_width" "$message"
    else
        print -r -- "${level:u}: $message"
    fi
    print -n -r -- 'Press any key to continue...'
    read -u 0 -k 1 -s -r
    print
}

# Centered confirmation popup using gum style + gum confirm.
# Returns 0 on yes, 1 on no/cancel.
worktree_confirm() {
    emulate -L zsh
    local message="$1" affirmative="${2:-Yes}" negative="Cancel" rc=0
    local geometry frame_width line label value colored_message

    if _worktree_popup_gum; then
        # Keep the message compact; gum confirm adds its own interactive UI
        # around this text, so sizing it to the terminal height makes it overflow.
        geometry="$(worktree_manager_terminal_geometry)"
        frame_width=$(( ${geometry%% *} - 4 ))
        (( frame_width < 20 )) && frame_width=20
        while IFS= read -r line; do
            if [[ "$line" == *:* ]]; then
                label="${line%%:*}:"
                value="${line#*:}"
                colored_message+="$(gum style --foreground "$WM_ACCENT" --bold "$label")"
                colored_message+="$(gum style --foreground "$WM_HIGHLIGHT" "$value")"
            else
                colored_message+="$(gum style --foreground "$WM_HIGHLIGHT" "$line")"
            fi
            colored_message+=$'\n'
        done <<< "$message"
        colored_message="${colored_message%$'\n'}"
        local styled_message
        styled_message=$(gum style --border rounded --border-foreground "$WM_BORDER" \
            --padding '1 2' --width "$frame_width" "$colored_message")
        gum confirm \
            --prompt.foreground="$WM_HIGHLIGHT" \
            --selected.foreground="#FFFFFF" --selected.background="$WM_SELECT_BG" \
            --unselected.foreground="#8a8a8a" \
            --affirmative="$affirmative" --negative="$negative" \
            "$styled_message" || rc=$?
    else
        print -r -- "$message"
        print -n -r -- "Type ${affirmative:-yes} to confirm: "
        local answer
        IFS= read -r answer || return 1
        [[ "$answer" == "${affirmative:-yes}" ]] || rc=1
    fi
    return $rc
}

manager_show_notice() {
    emulate -L zsh
    local level="$1" message="$2"
    tmux display-popup -E -w 80% -h 60% \
        "zsh ${(qq)WM_SELF} __notice ${(qq)level} ${(qq)message}" && return 0
    worktree_notice "$level" "$message"
}

# Absolute destination for a rename; echoes it on success, non-zero on cancel.
worktree_popup_destination() {
    emulate -L zsh
    local current="$1" destination
    if _worktree_popup_gum; then
        destination=$(gum-input input \
            --header="Rename worktree — new absolute path" \
            --prompt="Path: " \
            --placeholder="$(manager_display_path "$current")") || return 1
    else
        print -u2 -n -r -- 'Destination (absolute path; blank cancels): '
        IFS= read -r destination || return 1
    fi
    [[ "$destination" == /* ]] || return 1
    print -r -- "$destination"
}

# Entry point for `__action`. Returns 0 only when the worktree actually changed,
# so the picker refreshes on success and stays put on cancel/failure.
worktree_popup() {
    emulate -L zsh
    local action="$1"; shift
    local rc=0 message notice_level=error
    case "$action" in
        checkout) manager_checkout "$@" || rc=$? ;;
        rename)   manager_mutation ctrl-r "$@" || rc=$? ;;
        remove)   manager_mutation ctrl-d "$@" || rc=$? ;;
        *) print -u2 -r -- "worktree-manager: unknown action: $action"; return 2 ;;
    esac
    if (( rc == 0 )); then
        case "$action" in
            checkout) message='Checkout completed.' ;;
            rename) message='Worktree renamed.' ;;
            remove) message='Worktree removed.' ;;
        esac
    elif [[ -n "$feedback" ]]; then
        message="$feedback"
        [[ "$message" == 'No available branches.' ]] && notice_level=info
        worktree_notice "$notice_level" "$message"
    fi
    if (( rc == 0 )); then
        worktree_notice success "$message"
    fi
    return $rc
}

# Run deletion in its own window; notify the suspended manager picker to rescan
# after the user has seen the result and dismissed this window.
worktree_remove_job() {
    emulate -L zsh
    local repo="$1" selected="$2" force="$3" manager_window="$4" rc=0 message
    if _worktree_popup_gum; then
        gum spin --spinner dot --title "Removing ${selected:t}..." --show-output -- \
            zsh "$WM_SELF" __remove-action "$repo" "$selected" "$force" || rc=$?
    else
        print -r -- "Removing $selected..."
        remove_worktree "$repo" "$selected" "$force" || rc=$?
    fi
    if (( rc == 0 )); then
        message='Worktree deleted successfully.'
        worktree_notice success "$message"
    else
        message="Worktree deletion failed (exit $rc). Check the error above."
        worktree_notice error "$message"
    fi
    tmux send-keys -t "$manager_window" C-f
    return "$rc"
}

worktree_remove_action() {
    remove_worktree "$@"
}
