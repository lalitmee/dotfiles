#!/usr/bin/env zsh

# Source the user's Zsh profile for PATH/environment
[[ -f ~/.zprofile ]] && source ~/.zprofile

# -------------------------------------------------------------------
# Config
# -------------------------------------------------------------------
CONFIG_FILE="$HOME/.config/tmux/ai-docs-picker.conf"

notify_msg() {
  local msg="$1"
  if [[ -n "${TMUX:-}" ]]; then
    tmux display-message "$msg"
  else
    printf '%s\n' "$msg" >&2
    sleep 1.5
  fi
}

# -------------------------------------------------------------------
# Check dependencies
# -------------------------------------------------------------------
if ! command -v fd >/dev/null 2>&1; then
  notify_msg "Error: 'fd' not found. Please install it."
  exit 1
fi

if ! command -v fzf >/dev/null 2>&1; then
  notify_msg "Error: 'fzf' not found. Please install it."
  exit 1
fi

# -------------------------------------------------------------------
# Source config
# -------------------------------------------------------------------
AI_DOCS_FOLDERS=()
if [[ -f "$CONFIG_FILE" ]]; then
  source "$CONFIG_FILE"
else
  notify_msg "Warning: $CONFIG_FILE not found. Create it with AI_DOCS_FOLDERS array."
  exit 0
fi

if [[ ${#AI_DOCS_FOLDERS[@]} -eq 0 ]]; then
  notify_msg "Warning: AI_DOCS_FOLDERS is empty in $CONFIG_FILE."
  exit 0
fi

# -------------------------------------------------------------------
# Resolve git root
# -------------------------------------------------------------------
if [[ -n "${TMUX:-}" ]]; then
  pane_dir=$(tmux display-message -p '#{pane_current_path}')
else
  pane_dir="${REX_TARGET_DIR:-$PWD}"
fi
git_root=$(git -C "$pane_dir" rev-parse --show-toplevel 2>/dev/null || true)

if [[ -z "$git_root" ]]; then
  notify_msg "Error: Not inside a git repository."
  exit 0
fi

# -------------------------------------------------------------------
# Build fd search for each configured folder
# -------------------------------------------------------------------
fd_cmd="fd"
preview_cmd="cat {}"
if command -v bat >/dev/null 2>&1; then
  preview_cmd="bat --style=numbers --color=always {}"
elif command -v batcat >/dev/null 2>&1; then
  preview_cmd="batcat --style=numbers --color=always {}"
fi

results_file=$(mktemp)
trap "rm -f '$results_file'" EXIT

for folder in "${AI_DOCS_FOLDERS[@]}"; do
  target_dir="$git_root/$folder"
  if [[ -d "$target_dir" ]]; then
    "$fd_cmd" --type f --extension md . "$target_dir" >> "$results_file" 2>/dev/null
  fi
done

# -------------------------------------------------------------------
# Sort and deduplicate
# -------------------------------------------------------------------
sorted_file=$(sort -u "$results_file" 2>/dev/null || true)
if [[ -z "$sorted_file" ]]; then
  notify_msg "No .md files found in configured folders."
  exit 0
fi

# -------------------------------------------------------------------
# FZF picker
# -------------------------------------------------------------------
# Shared hint styling: keys blue, values yellow.
source "${0:A:h}/lib/popup-style.sh"

fzf_output=$(echo "$sorted_file" | fzf \
  --bind="change:first" \
  --reverse \
  --delimiter / \
  --with-nth -2,-1 \
  --header "$(popup_hints \
    'Enter:new window' 'C-v:split right' 'C-s:split bottom')" \
  --preview "$preview_cmd" \
  --preview-window=right:60%:wrap \
  --prompt "Review > " \
  --expect=enter,ctrl-v,ctrl-s || true)

if [[ -z "$fzf_output" ]]; then
  exit 0
fi

key=$(printf '%s\n' "$fzf_output" | sed -n '1p')
selected=$(printf '%s\n' "$fzf_output" | sed -n '2p')

if [[ -z "$selected" ]]; then
  exit 0
fi

# -------------------------------------------------------------------
# Derive window name from folder + file
# -------------------------------------------------------------------

# Resolve absolute path for the selected file
absolute_selected="$selected"
if [[ "$absolute_selected" != /* ]]; then
  # Interpret relative paths as relative to the git root
  if command -v realpath >/dev/null 2>&1; then
    absolute_selected=$(cd "$git_root" && realpath -m -- "$absolute_selected")
  else
    absolute_selected="$git_root/$absolute_selected"
  fi
fi

# If the user requested a split, open in a new pane and return early
case "$key" in
  ctrl-v)
    if [[ -n "${TMUX:-}" ]]; then
      tmux split-window -h nvim "$absolute_selected"
    elif [[ -n "${REX_BLOCK:-}" ]]; then
      rex split ${REX_TARGET_BLOCK:+-b "$REX_TARGET_BLOCK"} --split=right -- nvim "$absolute_selected"
    fi
    exit 0
    ;;
  ctrl-s)
    if [[ -n "${TMUX:-}" ]]; then
      tmux split-window -v nvim "$absolute_selected"
    elif [[ -n "${REX_BLOCK:-}" ]]; then
      rex split ${REX_TARGET_BLOCK:+-b "$REX_TARGET_BLOCK"} --split=below -- nvim "$absolute_selected"
    fi
    exit 0
    ;;
esac

# Path relative to git root (used for parent-dir matching and filename)
relative_path=${absolute_selected#"$git_root/"}

# Derive parent directory name (folder containing the file)
parent_dir="${relative_path%/*}"
parent_name="${parent_dir##*/}"

window_prefix=""

# Prefer explicit mapping from AI_DOCS_PREFIXES if available
if [[ ${(P)+AI_DOCS_PREFIXES} -ne 0 ]]; then
  for mapping in "${AI_DOCS_PREFIXES[@]}"; do
    local_key=${mapping%%:*}
    local_prefix=${mapping#*:}
    if [[ "$parent_name" == "$local_key" ]]; then
      window_prefix="$local_prefix"
      break
    fi
  done
fi

# Fallback prefix when no mapping matches
if [[ -z "$window_prefix" ]]; then
  window_prefix="adr"
fi

filename=${relative_path##*/}
filename=${filename%.md}

# Strip leading YYYY-MM-DD- if present to keep only the doc context
clean_filename=${filename#[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-}

window_name="$window_prefix:$clean_filename"

# -------------------------------------------------------------------
# Open in new window/tab with nvim
# -------------------------------------------------------------------
if [[ -n "${TMUX:-}" ]]; then
  tmux new-window -n "$window_name" nvim "$absolute_selected"
elif [[ -n "${REX_BLOCK:-}" ]]; then
  zsh "$HOME/.config/rex/scripts/sesh/new-tab.sh" "$window_name" -c "$git_root" -- nvim "$absolute_selected"
fi
