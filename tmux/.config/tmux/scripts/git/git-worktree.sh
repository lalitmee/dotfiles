#!/usr/bin/env zsh

# ============================================================================
# GIT-WORKTREE.SH - Main Entry Point for Git Worktree Management
# ============================================================================
# Simple, clean main script that orchestrates worktree operations
#
# Usage:
#   git-worktree.sh              # Interactive menu
#   git-worktree.sh create       # Create new worktree
#   git-worktree.sh switch       # Switch to worktree
#   git-worktree.sh delete       # Delete worktree
#   git-worktree.sh --debug      # Run with debug logging enabled

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Source libraries
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/git-utils.sh"
# Shared hint styling: keys blue, values yellow.
source "$SCRIPT_DIR/../lib/popup-style.sh"

# Check for debug flag
if [[ "$1" == "--debug" ]]; then
    export DEBUG_MODE="true"
    log "Debug mode enabled"
    shift
fi

# Setup environment
setup_environment

# Ensure we're in a git repo
ensure_git_repo

# Get repository information
REPO_INFO=$(get_repo_info)
REPO_ROOT=$(echo "$REPO_INFO" | cut -d'|' -f1)
REPO_NAME=$(echo "$REPO_INFO" | cut -d'|' -f2)
WORKTREE_DIR=$(echo "$REPO_INFO" | cut -d'|' -f3)

log "Repo Root: $REPO_ROOT"
log "Repo Name: $REPO_NAME"
log "Worktree Dir: $WORKTREE_DIR"

# Ensure the worktrees directory exists
mkdir -p "$WORKTREE_DIR"

open_mux_window() {
    local window_name="$1"
    local cwd="$2"
    local cmd_string="$3"

    if [[ -n "${TMUX:-}" ]]; then
        if [[ -n "$cwd" ]]; then
            tmux new-window -c "$cwd" -n "$window_name" "$cmd_string"
        else
            tmux new-window -n "$window_name" "$cmd_string"
        fi
    elif [[ -n "${REX_BLOCK:-}" ]]; then
        if [[ -n "$cwd" ]]; then
            zsh "$HOME/.config/rex/scripts/sesh/new-tab.sh" "$window_name" -c "$cwd" -- zsh -lc "$cmd_string"
        else
            zsh "$HOME/.config/rex/scripts/sesh/new-tab.sh" "$window_name" -- zsh -lc "$cmd_string"
        fi
    else
        zsh -lc "$cmd_string"
    fi
}

# ============================================================================
# Main Menu
# ============================================================================
main_menu()
            {
    echo -e "Create\nSwitch\nDelete" | gum filter --header "Git Worktree Manager"
}

# ============================================================================
# Create Worktree Function
# ============================================================================
create_worktree() {
    log "Attempting to create a new worktree"
    COPY_EXTRA_FILES_FLAG=""

    # Use fzf instead of gum to avoid TTY issues in tmux popups
    if command -v fzf >/dev/null 2>&1; then
        CREATE_OUTPUT=$(echo -e "Create new branch\nSelect existing branch" |
            fzf --bind="change:first" --expect=ctrl-y \
                --prompt="Choose option: " \
                --header="Ctrl-Y: also select extra files")
        if [[ "$CREATE_OUTPUT" == *$'\n'* ]]; then
            CREATE_KEY="${CREATE_OUTPUT%%$'\n'*}"
            CREATE_OPTION="${CREATE_OUTPUT#*$'\n'}"
        else
            CREATE_KEY=""
            CREATE_OPTION="$CREATE_OUTPUT"
        fi

        if [[ "$CREATE_KEY" == "ctrl-y" ]]; then
            COPY_EXTRA_FILES_FLAG="--copy-additional-files"
        fi
    else
        # Fallback to simple input if fzf not available
        CREATE_OPTION=$(echo -e "Create new branch\nSelect existing branch" | head -1)
    fi

    if [ "$CREATE_OPTION" = "Create new branch" ]; then
        log "User selected: Create new branch"

        # Use fzf instead of gum to avoid TTY issues in tmux popups
        if command -v fzf >/dev/null 2>&1; then
            BASE_BRANCH=$(git branch | fzf --bind="change:first" --prompt="Select a base branch for the new worktree: ")
            BASE_BRANCH=$(echo "$BASE_BRANCH" | sed 's/^[* +-]*//' | xargs)
        else
            # Fallback to simple selection if fzf not available
            BASE_BRANCH=$(git branch | head -5 | tail -1 | sed 's/^[* +-]*//' | xargs)
        fi

        if [ -z "$BASE_BRANCH" ]; then
            log "Worktree creation failed: No base branch selected"
            gum style --foreground "212" "No base branch selected. Exiting..."
            sleep 2
            exit 1
        fi

        BRANCH_NAME=$(gum-input input --placeholder "Enter new branch name")

        if [ -z "$BRANCH_NAME" ]; then
            log "Worktree creation failed: Branch name was empty"
            gum style --foreground "212" "Branch name cannot be empty. Exiting..."
            sleep 2
            exit 1
        fi

        log "Preparing to create worktree for new branch '$BRANCH_NAME' from '$BASE_BRANCH'"

        # Prompt for folder name
        FOLDER_NAME=$(prompt_folder_name "$BRANCH_NAME" "$WORKTREE_DIR")
        if [ $? -ne 0 ]; then
            log "Worktree creation failed: Folder name selection cancelled or failed"
            gum style --foreground "212" "Folder name selection cancelled. Exiting..."
            sleep 2
            exit 1
        fi

        WINDOW_NAME=$(generate_window_name "$FOLDER_NAME")

        # CLEAN CALL - NO COMPLEX ESCAPING!
        open_mux_window "$WINDOW_NAME" "$REPO_ROOT" \
            "$SCRIPT_DIR/workers/worktree-create.sh '$REPO_ROOT' '$WORKTREE_DIR' '$BRANCH_NAME' '$BASE_BRANCH' '$FOLDER_NAME' '$COPY_EXTRA_FILES_FLAG'"

    elif [ "$CREATE_OPTION" = "Select existing branch" ]; then
        log "User selected: Select existing branch"

        # Use fzf instead of gum to avoid TTY issues in tmux popups
        if command -v fzf >/dev/null 2>&1; then
            BRANCH_NAME=$(git branch | fzf --bind="change:first" --prompt="Select a branch ")
            BRANCH_NAME=$(echo "$BRANCH_NAME" | sed 's/^[* +-]*//' | xargs)
        else
            # Fallback to simple selection if fzf not available
            BRANCH_NAME=$(git branch | head -5 | tail -1 | sed 's/^[* +-]*//' | xargs)
        fi

        if [ -z "$BRANCH_NAME" ]; then
            log "Worktree creation failed: No branch selected"
            gum style --foreground "212" "No branch selected. Exiting..."
            sleep 2
            exit 1
        fi

        log "Preparing to create worktree for existing branch '$BRANCH_NAME'"

        # Prompt for folder name
        FOLDER_NAME=$(prompt_folder_name "$BRANCH_NAME" "$WORKTREE_DIR")
        if [ $? -ne 0 ]; then
            log "Worktree creation failed: Folder name selection cancelled or failed"
            gum style --foreground "212" "Folder name selection cancelled. Exiting..."
            sleep 2
            exit 1
        fi

        WINDOW_NAME=$(generate_window_name "$FOLDER_NAME")

        # CLEAN CALL - NO COMPLEX ESCAPING!
        open_mux_window "$WINDOW_NAME" "$REPO_ROOT" \
            "$SCRIPT_DIR/workers/worktree-create.sh '$REPO_ROOT' '$WORKTREE_DIR' '$BRANCH_NAME' '' '$FOLDER_NAME' '$COPY_EXTRA_FILES_FLAG'"
    fi
}

# ============================================================================
# Switch Worktree Function
# ============================================================================
switch_worktree()
                  {
    log "Attempting to switch to a worktree"

    FZF_OUTPUT=$(git worktree list | fzf \
        --ansi \
        --bind="change:first" \
        --expect=ctrl-y \
        --prompt="Select a worktree to switch to: " \
        --header="$(popup_hints 'Ctrl-Y:also select extra files')")
    if [[ "$FZF_OUTPUT" == *$'\n'* ]]; then
        KEY="${FZF_OUTPUT%%$'\n'*}"
        SELECTED_WORKTREE="${FZF_OUTPUT#*$'\n'}"
    else
        KEY=""
        SELECTED_WORKTREE="$FZF_OUTPUT"
    fi
    WORKTREE=$(echo "$SELECTED_WORKTREE" | awk '{print $1}')

    if [ -n "$WORKTREE" ]; then
        log "Switching to worktree '$WORKTREE'"
        BRANCH_NAME=$(basename "$WORKTREE")
        WINDOW_NAME=$(generate_window_name "$BRANCH_NAME")
        COPY_EXTRA_FILES_FLAG=""
        if [[ "$KEY" == "ctrl-y" ]]; then
            COPY_EXTRA_FILES_FLAG="--copy-additional-files"
        fi

        # CLEAN CALL - NO COMPLEX ESCAPING!
        open_mux_window "$WINDOW_NAME" "$WORKTREE" \
            "$SCRIPT_DIR/workers/worktree-switch.sh '$WORKTREE' '$BRANCH_NAME' '$REPO_ROOT' '$COPY_EXTRA_FILES_FLAG'"
    else
        log "Worktree switch cancelled"
    fi
}

# ============================================================================
# Delete Worktree Function
# ============================================================================
delete_worktree()
                  {
    log "Attempting to delete a worktree"

    FZF_OUTPUT=$(git worktree list | fzf --bind="change:first" --prompt="Select a worktree to delete: " --expect=ctrl-d)
    KEY=$(echo "$FZF_OUTPUT" | head -n1)
    WORKTREE_TO_DELETE=$(echo "$FZF_OUTPUT" | tail -n1 | awk '{print $1}')

    if [ -n "$WORKTREE_TO_DELETE" ]; then
        worktree_name=$(basename "$WORKTREE_TO_DELETE")
        cleaned_name=$(generate_window_name "$worktree_name")
        WINDOW_NAME="delete:${cleaned_name}"
        FORCE_FLAG=""

        if [ "$KEY" = "ctrl-d" ]; then
            FORCE_FLAG="--force"
            log "Preparing to force delete worktree '$WORKTREE_TO_DELETE'"
        else
            log "Preparing to delete worktree '$WORKTREE_TO_DELETE'"
        fi

        # CLEAN CALL - NO COMPLEX ESCAPING!
        open_mux_window "$WINDOW_NAME" "" \
            "$SCRIPT_DIR/workers/worktree-delete.sh '$REPO_ROOT' '$WORKTREE_TO_DELETE' '$FORCE_FLAG'"
    else
        log "Worktree deletion cancelled"
    fi
}

# ============================================================================
# Main Logic
# ============================================================================
if [ -n "$1" ]; then
    ACTION=$1
else
    ACTION=$(main_menu)
fi

case "$ACTION" in
    "Create" | "create")
        create_worktree
        ;;
    "Switch" | "switch")
        switch_worktree
        ;;
    "Delete" | "delete")
        delete_worktree
        ;;
    *)
        log "Unknown action: $ACTION"
        exit 1
        ;;
esac

# vim:fdm=marker
