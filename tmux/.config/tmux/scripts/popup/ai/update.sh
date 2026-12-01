#!/usr/bin/env zsh

# A script to update the AI CLI tools used with the tmux popup.
# It uses 'gum' for styled output and displays a summary of version changes.
# It will automatically run in a tmux popup if launched from within a tmux session.

# --- Self-bootstrap when invoked from tmux without a TTY ---
# If running inside tmux and not already in an update window, re-exec in a new tmux window
# under a login/interactive zsh so PATH (npm/yarn) and other env are loaded properly.
if [[ -n "$TMUX" && -z "$AI_UPDATE_IN_WINDOW" ]]; then
    # Set window name based on update mode
    if [[ "$UPDATE_MODE" == "--non-interactive" ]]; then
        WINDOW_NAME="ai-update-auto"
    elif [[ "$UPDATE_MODE" == "--interactive" ]]; then
        WINDOW_NAME="ai-update-manual"
    else
        WINDOW_NAME="ai-update"
    fi

    # Restore stderr after Znap prompt setup so gum inherits a terminal on both streams.
    tmux new-window -n "$WINDOW_NAME" "zsh -lic \"AI_UPDATE_IN_WINDOW=1 UPDATE_MODE='$UPDATE_MODE' '$0' 2>&1\""
    exit 0
fi

ai_update_spinner() {
    local title="$1"; shift
    local cols width template frame rc
    local -a frames=( '⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏' )
    if [[ -n "$TMUX" ]]; then
        cols=$(tmux display-message -p '#{window_width}' 2>/dev/null || tput cols 2>/dev/null || echo 80)
    else
        cols=$(tput cols 2>/dev/null || echo 80)
    fi
    (( cols > 0 )) || cols=80
    width=$(( cols - 2 ))
    (( width < 20 )) && width=20
    template=$(CLICOLOR_FORCE=1 gum style --border rounded --border-foreground '#00AAFF' \
        --border-background '#193549' --background '#193549' --foreground '#FFC600' \
        --padding '1 0' --margin 0 --width "$width" --align center \
        $'\u2800 '"$title") || { "$@" >/dev/null 2>&1; return $?; }
    local placeholder=$'\u2800' index=1
    local -a box_lines=("${(@f)template}")
    local purple=$'\033[38;2;150;126;251;48;2;25;53;73m'
    local yellow=$'\033[38;2;255;198;0;48;2;25;53;73m'
    frame=${template//${placeholder}/${purple}${frames[index]}${yellow}}
    print -r -- "$frame"
    "$@" >/dev/null 2>&1 &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        sleep 0.08
        kill -0 "$pid" 2>/dev/null || break
        if [[ -t 1 ]]; then
            (( index = index % ${#frames} + 1 ))
            frame=${template//${placeholder}/${purple}${frames[index]}${yellow}}
            print -n -r -- $'\033['"${#box_lines}"$'A\r'"$frame"$'\n'
        fi
    done
    wait "$pid"
    rc=$?
    [[ -t 1 ]] && print -n -r -- $'\033['"${#box_lines}"$'A\r\033[J'
    return $rc
}

is_mise_managed_tool() {
    local bin_name="$1"
    local mise_tool="$2"

    command -v mise >/dev/null 2>&1 || return 1

    # Use `mise ls --current --installed` rather than `mise current`, which exits 0
    # for lazy/uninstalled tools and registry tools without an active installation.
    local installed_line
    installed_line=$(mise ls --current --installed "$mise_tool" 2>/dev/null | awk 'NF >= 2 {print; exit}')
    [[ -n "$installed_line" ]] || return 1

    local bin_path
    bin_path=$(whence -p "$bin_name" 2>/dev/null) || return 1

    local mise_bin
    mise_bin=$(mise which "$bin_name" 2>/dev/null) || true

    local mise_data_dir="${MISE_DATA_DIR:-$HOME/.local/share/mise}"
    if [[ -n "$mise_bin" && ( "$bin_path" == "$mise_bin" || "${bin_path:A}" == "${mise_bin:A}" ) ]]; then
        return 0
    fi
    if [[ "$bin_path" == "$mise_data_dir/shims/"* || "$bin_path" == "$mise_data_dir/command-wrappers/"* || "$bin_path" == */mise/shims/* || "$bin_path" == */mise/command-wrappers/* ]]; then
        return 0
    fi

    return 1
}

get_mise_tool_version() {
    local mise_tool="$1"
    local version
    version=$(mise ls --current --installed "$mise_tool" 2>/dev/null | awk 'NF >= 2 {print $2; exit}')
    if [[ -n "$version" ]]; then
        echo "$version"
    else
        echo "Unknown"
    fi
}

run_with_captured_output() {
    local title="$1"
    local out_file="$2"
    shift 2

    local status_code=0
    if command -v gum >/dev/null 2>&1; then
        ai_update_spinner "$title" sh -c 'out="$1"; shift; "$@" > "$out" 2>&1' _ "$out_file" "$@" || status_code=$?
    else
        gum_style "$title"
        "$@" > "$out_file" 2>&1 || status_code=$?
    fi
    return $status_code
}

# --- Main update logic is wrapped in a function ---
run_updates() {
    # Source shared utils if available
    if [[ -f "$HOME/.config/bin/utils.zsh" ]]; then
        source "$HOME/.config/bin/utils.zsh"
    elif [[ -f "$HOME/dotfiles/scripts/install/utils.zsh" ]]; then
        source "$HOME/dotfiles/scripts/install/utils.zsh"
    fi
    set +e  # Ensure script doesn't exit on uncaught errors

    local -a update_summary
    update_summary=("Package,Status,Old Version,New Version")

    # --- Helper to get version of non-npm tools ---
    get_agy_version() {
        agy --version 2>/dev/null || echo "Unknown"
    }

    get_opencode_version() {
        opencode --version 2>/dev/null | awk '{print $NF}' || echo "Unknown"
    }

    get_pi_version() {
        pi --version 2>/dev/null || echo "Unknown"
    }
    # 1. Dependency Check
    for cmd in gum gum_style; do
        if ! command_exists "$cmd"; then
            echo "❌ Critical Error: '$cmd' command not found. Please ensure it is installed and in your PATH."
            exit 1
        fi
    done

    for cmd in npm curl; do
        if ! command_exists "$cmd"; then
            gum_style "❌ Critical Error: '$cmd' command not found. Please ensure it is installed."
            exit 1
        fi
    done

    gum_style "🚀 Starting AI CLI Updater..."

    # --- Helper function to update a global npm package ---
    update_npm_package() {
        local package_name_with_tag=$1
        # Extract the base package name by removing the tag (e.g., '@latest').
        # This is crucial for checking the currently installed version.
        local base_package_name=$(echo "$package_name_with_tag" | sed -E 's/@[^@]*$//')

        local old_version=$(get_npm_version "$base_package_name")

        # Capture both stdout and stderr to check for errors
        local install_output
        local install_status=0
        local tmp_out
        tmp_out=$(mktemp)

        if command -v gum >/dev/null 2>&1; then
            ai_update_spinner "Updating $package_name_with_tag..." \
                sh -c 'npm install -g "$1" > "$2" 2>&1' _ "$package_name_with_tag" "$tmp_out" || install_status=$?
        else
            gum_style "Checking for updates for: $package_name_with_tag..."
            npm install -g "$package_name_with_tag" > "$tmp_out" 2>&1 || install_status=$?
        fi

        install_output=$(<"$tmp_out")
        rm -f "$tmp_out"

        if [[ $install_status -eq 0 ]]; then
            local new_version=$(get_npm_version "$base_package_name")
            local status_icon="➡️" # Default: No Change

            if [[ "$old_version" == "Not Installed" ]]; then
                status_icon="✨" # Newly Installed
            elif [[ "$old_version" != "$new_version" ]]; then
                status_icon="⬆️" # Updated
            fi

            gum_style "✅ Success: $package_name_with_tag processed."
            update_summary+=("$base_package_name,$status_icon,$old_version,$new_version")
        else
            # Check for ENOTEMPTY error
            if echo "$install_output" | grep -q "ENOTEMPTY"; then
                gum_style "⚠️  ENOTEMPTY error detected. Attempting to fix..."

                # Try to find the installation path to remove
                # We assume the standard global node_modules location
                local npm_root=$(npm root -g)
                local package_path="$npm_root/$base_package_name"

                if [[ -d "$package_path" ]]; then
                    gum_style "🗑️  Removing corrupted installation at: $package_path"
                    rm -rf "$package_path"

                    local retry_status=0
                    local retry_out
                    retry_out=$(mktemp)

                    if command -v gum >/dev/null 2>&1; then
                        ai_update_spinner "Retrying installation for $package_name_with_tag..." \
                            sh -c 'npm install -g "$1" > "$2" 2>&1' _ "$package_name_with_tag" "$retry_out" || retry_status=$?
                    else
                        gum_style "🔄 Retrying installation..."
                        npm install -g "$package_name_with_tag" > "$retry_out" 2>&1 || retry_status=$?
                    fi

                    install_output=$(<"$retry_out")
                    rm -f "$retry_out"

                    if [[ $retry_status -eq 0 ]]; then
                        local new_version=$(get_npm_version "$base_package_name")
                        gum_style "✅ Success: $package_name_with_tag installed after fix."
                        update_summary+=("$base_package_name,✨,$old_version,$new_version (Fixed)")
                        return 0
                    else
                        gum_style "❌ Error: Retry failed for $package_name_with_tag."
                    fi
                else
                    gum_style "❌ Error: Could not locate package path at $package_path to fix."
                fi
            fi

            gum_style "❌ Error: Failed to update $package_name_with_tag."
            # print the error output for debugging
            echo "$install_output"
            update_summary+=("$base_package_name,❌,$old_version,Update Failed")
        fi
    }

    # --- Helper function to update a mise-managed tool ---
    update_mise_tool() {
        local display_name="$1"
        local mise_tool="$2"
        local old_version
        old_version=$(get_mise_tool_version "$mise_tool")

        local tmp_out upgrade_status=0 upgrade_output
        tmp_out=$(mktemp)
        run_with_captured_output "Updating $display_name (mise)..." "$tmp_out" mise upgrade "$mise_tool" || upgrade_status=$?
        upgrade_output=$(<"$tmp_out")
        rm -f "$tmp_out"

        if [[ $upgrade_status -eq 0 ]]; then
            local new_version
            new_version=$(get_mise_tool_version "$mise_tool")
            local status_icon="➡️"
            [[ "$old_version" != "$new_version" ]] && status_icon="⬆️"
            gum_style "✅ Success: $display_name processed."
            update_summary+=("$display_name,$status_icon,$old_version,$new_version")
        else
            gum_style "❌ Error: Failed to update $display_name via mise."
            [[ -n "$upgrade_output" ]] && echo "$upgrade_output"
            update_summary+=("$display_name,❌,$old_version,Update Failed")
        fi
    }

    # --- Helper function to update a CLI tool via its built-in updater ---
    update_cli_tool() {
        local display_name="$1"
        local spinner_title="$2"
        local version_fn="$3"
        shift 3

        local old_version
        old_version=$("$version_fn")

        local tmp_out cmd_status=0 cmd_output
        tmp_out=$(mktemp)
        run_with_captured_output "$spinner_title" "$tmp_out" "$@" || cmd_status=$?
        cmd_output=$(<"$tmp_out")
        rm -f "$tmp_out"

        if [[ $cmd_status -eq 0 ]]; then
            local new_version
            new_version=$("$version_fn")
            local status_icon="➡️"
            [[ "$old_version" != "$new_version" ]] && status_icon="⬆️"
            gum_style "✅ Success: $display_name updated."
            update_summary+=("$display_name,$status_icon,$old_version,$new_version")
        else
            gum_style "❌ Error: Failed to update $display_name."
            [[ -n "$cmd_output" ]] && echo "$cmd_output"
            update_summary+=("$display_name,❌,$old_version,Update Failed")
        fi
    }

    # Check update mode (prefer environment variable over command line args)
    UPDATE_MODE="${UPDATE_MODE:-${1:-all}}"  # Env var takes precedence, then arg, then 'all'

    # 2. Update NPM / mise-managed Packages (Non-interactive)
    if [[ "$UPDATE_MODE" == "all" || "$UPDATE_MODE" == "--non-interactive" ]]; then
        if is_mise_managed_tool claude claude; then
            update_mise_tool "claude" "claude"
        else
            update_npm_package "@anthropic-ai/claude-code@latest"
        fi

        if is_mise_managed_tool codex codex; then
            update_mise_tool "codex" "codex"
        else
            update_npm_package "@openai/codex@latest"
        fi
    fi

    # 2.5 Update Non-NPM Tools
    if [[ "$UPDATE_MODE" == "all" || "$UPDATE_MODE" == "--non-interactive" ]]; then
        gum_style "🔄 Updating non-interactive tools..."

        # OpenCode V2 is installed via its own installer (or mise); npm's opencode-ai@latest is V1.
        if is_mise_managed_tool opencode opencode; then
            update_mise_tool "opencode" "opencode"
        elif command_exists opencode; then
            update_cli_tool "opencode" "Updating OpenCode CLI..." get_opencode_version opencode upgrade
        else
            gum_style "OpenCode not installed, skipping update."
        fi

        # Antigravity CLI: Update via mise or built-in updater
        if is_mise_managed_tool agy antigravity-cli; then
            update_mise_tool "agy" "antigravity-cli"
        elif command_exists agy; then
            update_cli_tool "agy" "Updating Antigravity CLI (agy)..." get_agy_version agy update
        else
            gum_style "Antigravity CLI (agy) not installed, skipping update."
        fi

        # Pi: Update via mise or built-in updater
        if is_mise_managed_tool pi pi; then
            update_mise_tool "pi" "pi"
        elif command_exists pi; then
            update_cli_tool "pi" "Updating Pi Agent..." get_pi_version pi update pi
        else
            gum_style "Pi Agent not installed, skipping update."
        fi

    fi

    if [[ "$UPDATE_MODE" == "--interactive" ]]; then
        gum_style "ℹ️  No interactive AI tools are configured for auto-update."
    fi

    # 3. Display Final Summary Table
    echo

    # We disable exit-on-error here to ensure the script always waits for input,
    # even if the gum table command fails for some reason.
    set +e

    # Convert the summary array to a newline-separated string for piping to gum table
    local summary_string=""
    for row in "${update_summary[@]}"; do
        summary_string+="$row\n"
    done

    # Display the summary table
    gum_style "📊 Update Summary"
    echo

    if [[ ${#update_summary[@]} -gt 1 ]]; then
        # Use gum table for interactive display
        # The first line of summary_string is the header
        echo -e "$summary_string" | gum table \
            --border rounded \
            --height 10 \
            --print \
            --border.foreground "#00AAFF" \
            --header.foreground "#FFC600" \
            --cell.foreground "#FFC600"
    else
        gum_style "ℹ️  No updates were processed."
    fi

    gum_style "✨ Update process complete. ✨"

    echo
    # Wait for user input so they can see the results
    echo
    # gum table --print is non-interactive, so we always pause to let the user read
    if [[ -n "$AI_UPDATE_IN_WINDOW" || -t 0 ]]; then
        gum_style "Press any key to close..."
        read -k 1 -s -r 2>/dev/null || true
    fi
}

# Run the updates
run_updates
