#!/usr/bin/env zsh

# Preserve truecolor in gum output even when styling is captured through a pipe.
export CLICOLOR_FORCE=1
export FORCE_COLOR=1

zmodload -F zsh/datetime b:strftime 2>/dev/null || true

SERVER_LAST_SCRIPT="${SERVER_LAST_SCRIPT:-}"
SERVER_LAST_EXIT="${SERVER_LAST_EXIT:-}"
SERVER_LAST_DURATION="${SERVER_LAST_DURATION:-}"
SERVER_LAST_ENDED="${SERVER_LAST_ENDED:-}"

# {{{ discover_server_scripts
# Print package scripts that look like long-running app servers.
discover_server_scripts() {
    local package_json="$1"
    [[ -f "$package_json" ]] || return 0

    jq -r '
        (.scripts // {} | keys[])
        | select(test("^(dev|start|serve|server|watch|preview)(:.*)?$"; "i"))
    ' "$package_json" 2>/dev/null
}
# }}}

# {{{ discover_makefile_scripts
# Print Makefile targets that look like long-running app servers.
discover_makefile_scripts() {
    local makefile="$1"
    [[ -f "$makefile" ]] || return 0

    awk '
        /^[A-Za-z0-9_.-]+[[:space:]]*[:+?]?=/ { next }
        /^[A-Za-z0-9_.-]+(:[A-Za-z0-9_.-]+)?[[:space:]]*:/ && $0 !~ /^\./ {
            target = $0
            sub(/[[:space:]]*:([[:space:]].*|$)/, "", target)
            if (target ~ /^(dev|start|serve|server|watch|preview|run)(:[A-Za-z0-9_.-]+)?$/) {
                print target
            }
        }
    ' "$makefile" 2>/dev/null | sort -u
}
# }}}

# {{{ server_package_manager
server_package_manager() {
    local project_dir="$1"

    if [[ -f "$project_dir/bun.lock" || -f "$project_dir/bun.lockb" ]] && command -v bun >/dev/null 2>&1; then
        print -r -- bun
    elif [[ -f "$project_dir/pnpm-lock.yaml" ]] && command -v pnpm >/dev/null 2>&1; then
        print -r -- pnpm
    elif [[ -f "$project_dir/yarn.lock" ]] && command -v yarn >/dev/null 2>&1; then
        print -r -- yarn
    elif command -v npm >/dev/null 2>&1; then
        print -r -- npm
    elif command -v yarn >/dev/null 2>&1; then
        print -r -- yarn
    elif command -v bun >/dev/null 2>&1; then
        print -r -- bun
    fi
}
# }}}

# {{{ detect_project_type
detect_project_type() {
    local project_dir="$1"

    if [[ -f "$project_dir/package.json" ]]; then
        print -r -- "Node.js project"
    elif [[ -f "$project_dir/pyproject.toml" || -f "$project_dir/requirements.txt" ]]; then
        print -r -- "Python project"
    elif [[ -f "$project_dir/Cargo.toml" ]]; then
        print -r -- "Rust project"
    elif [[ -f "$project_dir/go.mod" ]]; then
        print -r -- "Go project"
    elif [[ -f "$project_dir/Gemfile" ]]; then
        print -r -- "Ruby project"
    elif [[ -f "$project_dir/Makefile" ]]; then
        print -r -- "Make-based project"
    else
        print -r -- "Unknown project type"
    fi
}
# }}}

# {{{ install_server_dependencies
install_server_dependencies() {
    local project_dir="$1"
    local package_manager="$2"

    [[ -d "$project_dir/node_modules" ]] && return 0

    print -- "Installing dependencies with $package_manager..."
    case "$package_manager" in
        bun) bun install ;;
        pnpm) pnpm install ;;
        yarn) yarn install ;;
        npm) npm install ;;
        *) return 1 ;;
    esac
}
# }}}

# {{{ server_action_key
server_action_key() {
    local index="$1"
    local -a keys=(1 2 3 4 5 6 7 8 9 0 a b c d e f g h i j k l m n o p r s t u v w x y z)
    print -r -- "${keys[$index]:-}"
}

server_mnemonic_for_index() {
    local index="$1"
    local script="${server_scripts[$index]:l}"
    local family="${script%%:*}"
    local mnemonic other other_script matches=0

    case "$family" in
        dev) mnemonic=d ;;
        start) mnemonic=s ;;
        serve) mnemonic=v ;;
        server) mnemonic=r ;;
        watch) mnemonic=w ;;
        preview) mnemonic=p ;;
        run) mnemonic=u ;;
        *) return 1 ;;
    esac

    for (( other = 1; other <= ${#server_scripts[@]}; other++ )); do
        # A positional key must always resolve to its own row.
        if [[ "$(server_action_key "$other")" == "$mnemonic" && other -ne index ]]; then
            return 1
        fi
        other_script="${server_scripts[$other]:l}"
        if [[ "${other_script%%:*}" == "$family" ]]; then
            (( ++matches ))
            # Prefer the plain script when namespaced variants exist.
            [[ "$other_script" == "$family" && other -ne index ]] && return 1
        fi
    done
    [[ "$script" == "$family" || matches -eq 1 ]] || return 1
    print -r -- "$mnemonic"
}

resolve_server_key() {
    local key="${1:l}"
    local index
    for (( index = 1; index <= ${#server_scripts[@]}; index++ )); do
        if [[ "$(server_action_key "$index")" == "$key" ]]; then
            print -r -- "$index"
            return 0
        fi
    done
    for (( index = 1; index <= ${#server_scripts[@]}; index++ )); do
        if [[ "$(server_mnemonic_for_index "$index")" == "$key" && -n "$key" ]]; then
            print -r -- "$index"
            return 0
        fi
    done
    return 1
}
# }}}

# {{{ centered palette rendering
server_hex_fg() {
    local hex="${1#\#}"
    printf '\e[38;2;%d;%d;%dm' "$(( 16#${hex[1,2]} ))" "$(( 16#${hex[3,4]} ))" "$(( 16#${hex[5,6]} ))"
}

server_terminal_geometry() {
    local cols lines
    if [[ -n "${TMUX:-}" ]]; then
        cols="$(tmux display-message -p '#{pane_width}' 2>/dev/null || print 100)"
        lines="$(tmux display-message -p '#{pane_height}' 2>/dev/null || print 30)"
    else
        cols="$(tput cols 2>/dev/null || print 100)"
        lines="$(tput lines 2>/dev/null || print 30)"
    fi
    print -r -- "$cols $lines"
}

center_server_line() {
    local content="$1"
    local visible_length="$2"
    local width="$3"
    local padding=$(( (width - visible_length) / 2 ))
    (( padding < 0 )) && padding=0
    printf '%*s%b' "$padding" '' "$content"
}

format_server_duration() {
    local secs="$1"
    (( secs < 0 )) && secs=0
    if (( secs >= 3600 )); then
        printf '%dh %02dm' $(( secs / 3600 )) $(( (secs % 3600) / 60 ))
    elif (( secs >= 60 )); then
        printf '%dm %02ds' $(( secs / 60 )) $(( secs % 60 ))
    else
        printf '%ds' "$secs"
    fi
}

format_server_end_time() {
    local epoch="$1"
    local formatted=""
    if [[ -n "$epoch" && "$epoch" != "0" ]]; then
        if (( $+builtins[strftime] )); then
            strftime -s formatted "%H:%M" "$epoch" 2>/dev/null || formatted=""
        fi
        if [[ -z "$formatted" ]]; then
            formatted="$(date -d "@$epoch" "+%H:%M" 2>/dev/null || date -r "$epoch" "+%H:%M" 2>/dev/null || print -r -- "--:--")"
        fi
        print -r -- "$formatted"
    else
        print -r -- "--:--"
    fi
}

render_server_menu() {
    local project_type="$1"
    local package_manager="$2"
    local geometry cols lines card_width inner_width index key mnemonic script
    local c_header c_accent c_muted c_key c_border c_worktree c_branch c_row
    local plain colored separator branch_name script_width command_width hint_width
    local script_label command_label script_cell command_cell hint
    local card_content card_box card_height pad_top margin_h
    local -a card_lines=()

    if ! command -v gum >/dev/null 2>&1; then
        print -u2 -- "Server palette requires gum."
        return 1
    fi

    geometry="$(server_terminal_geometry)"
    cols="${geometry%% *}"
    lines="${geometry##* }"
    card_width=78
    (( cols < card_width + 4 )) && card_width=$(( cols - 4 ))
    (( card_width < 48 )) && card_width=48
    inner_width=$(( card_width - 8 ))
    script_width=16
    hint_width=14
    if (( inner_width < 60 )); then
        script_width=12
        hint_width=0
    fi
    command_width=$(( inner_width - 1 - 7 - 3 - script_width - 3 ))
    (( hint_width > 0 )) && command_width=$(( command_width - 3 - hint_width ))

    c_header="$(server_hex_fg '#FFC600')"
    c_accent="$(server_hex_fg '#00AAFF')"
    c_muted="$(server_hex_fg '#9E9E9E')"
    c_key="$(server_hex_fg '#FFC600')"
    c_border="$(server_hex_fg '#185294')"
    c_worktree="$(server_hex_fg '#80FCFF')"
    c_branch="$(server_hex_fg '#3AD900')"
    separator="${c_border}$(printf '─%.0s' {1..$inner_width})\e[0m"
    branch_name="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || print -r -- detached)"

    card_lines+=("$(center_server_line "\e[1m${c_header}Workmux Server Launcher\e[0m" 23 "$inner_width")")
    card_lines+=("")
    plain="Worktree: ${PWD:t}   •   Branch:  $branch_name"
    colored="${c_accent}Worktree: \e[1m${c_worktree}${PWD:t}\e[0m   ${c_border}•\e[0m   ${c_accent}Branch: \e[1m${c_branch} $branch_name\e[0m"
    card_lines+=("$(center_server_line "$colored" "${#plain}" "$inner_width")")
    card_lines+=("$separator" "")

    for (( index = 1; index <= ${#server_scripts[@]}; index++ )); do
        key="$(server_action_key "$index")"
        mnemonic="$(server_mnemonic_for_index "$index")" || mnemonic='-'
        script="${server_scripts[$index]}"
        case "$(( (index - 1) % 5 ))" in
            0) c_row="$(server_hex_fg '#00AAFF')" ;;
            1) c_row="$(server_hex_fg '#3AD900')" ;;
            2) c_row="$(server_hex_fg '#FFC600')" ;;
            3) c_row="$(server_hex_fg '#80FCFF')" ;;
            4) c_row="$(server_hex_fg '#EE80E1')" ;;
        esac
        script_label="$script"
        if (( ${#script_label} > script_width )); then
            script_label="${script_label[1,$(( script_width - 1 ))]}…"
        fi
        if [[ "$package_manager" == "make" ]]; then
            command_label="make $script"
        else
            command_label="$package_manager run $script"
        fi
        if (( ${#command_label} > command_width )); then
            command_label="${command_label[1,$(( command_width - 1 ))]}…"
        fi
        printf -v script_cell '%-*s' "$script_width" "$script_label"
        printf -v command_cell '%-*s' "$command_width" "$command_label"
        colored=" ${c_border}[\e[1m${c_row}${key}\e[0m${c_border} / \e[1m${c_row}${mnemonic}\e[0m${c_border}]   \e[1m${c_row}${script_cell}\e[0m   ${c_muted}${command_cell}\e[0m"
        if (( hint_width > 0 )); then
            hint="press $key"
            [[ "$mnemonic" != '-' ]] && hint+=" or $mnemonic"
            printf -v hint '%-*s' "$hint_width" "$hint"
            colored+="   ${c_row}${hint}\e[0m"
        fi
        card_lines+=("$colored")
    done

    if [[ -n "${SERVER_LAST_SCRIPT:-}" ]]; then
        local last_result last_result_color last_plain last_colored
        if [[ "${SERVER_LAST_EXIT:-0}" == "0" ]]; then
            last_result="ok"
            last_result_color="$c_branch"
        else
            last_result="exit ${SERVER_LAST_EXIT}"
            last_result_color="$c_header"
        fi
        last_plain="Last: ${SERVER_LAST_SCRIPT} • ${last_result} • ${SERVER_LAST_DURATION:-0s} • ${SERVER_LAST_ENDED:---:--}"
        last_colored="${c_muted}Last: \e[1m${c_worktree}${SERVER_LAST_SCRIPT}\e[0m ${c_border}•\e[0m ${last_result_color}${last_result}\e[0m ${c_border}•\e[0m ${c_muted}${SERVER_LAST_DURATION:-0s}\e[0m ${c_border}•\e[0m ${c_muted}${SERVER_LAST_ENDED:---:--}\e[0m"
        card_lines+=("" "$(center_server_line "$last_colored" "${#last_plain}" "$inner_width")")
    fi

    card_lines+=("" "$separator")
    plain='[Enter] Default  •  [q] Shell'
    colored="${c_border}[\e[1m${c_key}Enter\e[0m${c_border}]${c_muted} Default  ${c_border}•  ${c_border}[\e[1m${c_accent}q\e[0m${c_border}]${c_muted} Shell\e[0m"
    card_lines+=("$(center_server_line "$colored" "${#plain}" "$inner_width")")

    card_content="$(printf '%b\n' "${card_lines[@]}")"
    card_box="$(gum style --background '' --border-background '' --foreground '' --border rounded --border-foreground '#00AAFF' --padding '1 2' --width "$card_width" "$card_content")"
    card_height="$(printf '%s\n' "$card_box" | wc -l | tr -d ' ')"
    pad_top=0
    (( lines > card_height )) && pad_top=$(( (lines - card_height) / 2 ))
    margin_h=0
    (( cols > card_width )) && margin_h=$(( (cols - card_width) / 2 ))

    clear
    for (( index = 1; index <= pad_top; index++ )); do print; done
    gum style --background '' --border-background '' --foreground '' --margin "0 $margin_h" "$card_box"
}
# }}}

# {{{ render_server_exit
render_server_exit() {
    local script="$1" exit_label="$2" duration="$3"
    local accent="$(server_hex_fg '#00AAFF')" key="$(server_hex_fg '#FFC600')"
    local muted="$(server_hex_fg '#9E9E9E')" result="$(server_hex_fg '#3AD900')"
    local reset=$'\e[0m' bold=$'\e[1m' content
    [[ "$exit_label" != ok ]] && result="$key"

    content="$(printf '%sServer %s%s%s exited (%s%s%s, %s).\n\n%s[r]%s Restart  •  %s[q]%s Shell  •  %s[any key]%s Palette%s' \
        "$muted" "$bold$accent" "$script" "$reset$muted" "$result" "$exit_label" "$reset$muted" "$duration" \
        "$bold$key" "$reset$muted" "$bold$accent" "$reset$muted" "$bold$accent" "$reset$muted" "$reset")"
    gum style --background '' --border-background '' --foreground '' \
        --border rounded --border-foreground '#00AAFF' --padding '1 2' "$content"
}
# }}}

# {{{ read_server_key
read_server_key() {
    local key="" saved_stty=""
    if [[ -t 0 ]]; then
        saved_stty=$(stty -g 2>/dev/null || true)
        stty -echo 2>/dev/null || true
    fi
    if ! read -r -k 1 key; then
        if [[ -n "$saved_stty" ]]; then
            stty "$saved_stty" 2>/dev/null || stty echo 2>/dev/null || true
        fi
        return 2
    fi
    if [[ "$key" == $'\e' ]]; then
        local rest=""
        while read -r -k 1 -t 0.02 rest 2>/dev/null; do key+="$rest"; done
    fi
    if [[ -n "$saved_stty" ]]; then
        stty "$saved_stty" 2>/dev/null || stty echo 2>/dev/null || true
    fi
    print -r -- "$key"
    return 0
}
# }}}

# {{{ run_server
run_server() {
    local project_dir="${1:-$PWD}"
    local package_json="$project_dir/package.json"
    local makefile="$project_dir/Makefile"
    local project_type package_manager selected_key selected_index selected_script
    local read_status post_key post_status start_epoch now_epoch exit_code duration_str ended_str exit_label
    local -a server_scripts

    if [[ ! -d "$project_dir" ]]; then
        print -u2 -- "Server runner: project directory does not exist: $project_dir"
        return 1
    fi
    cd -- "$project_dir" || return 1

    project_type="$(detect_project_type "$project_dir")"
    if [[ -f "$package_json" ]]; then
        package_manager="$(server_package_manager "$project_dir")"
        if [[ -z "$package_manager" ]]; then
            print -- "Server runner: bun, pnpm, yarn, or npm is unavailable."
            exec zsh -i
        fi

        if ! install_server_dependencies "$project_dir" "$package_manager"; then
            print -u2 -- "Server runner: dependency installation failed."
            exec zsh -i
        fi

        server_scripts=("${(@f)$(discover_server_scripts "$package_json")}")
        if (( ${#server_scripts[@]} == 0 )); then
            print -- "Server runner: no likely server scripts found in $package_json."
            exec zsh -i
        fi
    elif [[ -f "$makefile" ]] && command -v make >/dev/null 2>&1; then
        server_scripts=("${(@f)$(discover_makefile_scripts "$makefile")}")
        if (( ${#server_scripts[@]} == 0 )); then
            print -- "Server runner: detected $project_type; no likely server targets found in $makefile."
            exec zsh -i
        fi
        package_manager="make"
    else
        print -- "Server runner: detected $project_type; automatic server command discovery supports Node.js package scripts and Makefile server targets."
        exec zsh -i
    fi

    while true; do
        render_server_menu "$project_type" "$package_manager" || exec zsh -i
        printf '\e[?25l' >/dev/tty 2>/dev/null || true
        selected_key="$(read_server_key)"
        read_status=$?
        printf '\e[?25h' >/dev/tty 2>/dev/null || true

        if (( read_status == 2 )); then
            clear
            exit 0
        elif (( read_status != 0 )); then
            exec zsh -i
        fi

        case "$selected_key" in
            q|Q|$'\e')
                clear
                exec zsh -i
                ;;
            ''|$'\n'|$'\r')
                selected_index=1
                ;;
            *)
                selected_index="$(resolve_server_key "$selected_key")" || selected_index=''
                ;;
        esac
        [[ -n "$selected_index" ]] || continue
        selected_script="${server_scripts[$selected_index]}"

        while true; do
            clear
            if [[ "$package_manager" == "make" ]]; then
                print -- "Starting server: make $selected_script"
            else
                print -- "Starting server: $package_manager run $selected_script"
            fi
            start_epoch="${EPOCHSECONDS:-$(date +%s)}"
            trap ':' INT
            if [[ "$package_manager" == "make" ]]; then
                make "$selected_script"
            elif [[ "$package_manager" == "npm" ]]; then
                npm run "$selected_script"
            else
                "$package_manager" run "$selected_script"
            fi
            exit_code=$?
            trap - INT
            now_epoch="${EPOCHSECONDS:-$(date +%s)}"
            duration_str="$(format_server_duration $(( now_epoch - start_epoch )))"
            ended_str="$(format_server_end_time "$now_epoch")"

            SERVER_LAST_SCRIPT="$selected_script"
            SERVER_LAST_EXIT="$exit_code"
            SERVER_LAST_DURATION="$duration_str"
            SERVER_LAST_ENDED="$ended_str"

            if (( exit_code == 0 )); then
                exit_label="ok"
            else
                exit_label="exit $exit_code"
            fi
            print -- ""
            render_server_exit "$selected_script" "$exit_label" "$duration_str"

            post_key="$(read_server_key)"
            post_status=$?
            if (( post_status == 2 )); then
                exit 0
            fi
            case "$post_key" in
                r|R) continue ;;
                q|Q) exec zsh -i ;;
                *) break ;;
            esac
        done
    done
}
# }}}

if [[ "$ZSH_EVAL_CONTEXT" != *:file ]]; then
    run_server "${1:-$PWD}"
fi
