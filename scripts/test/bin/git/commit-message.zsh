#!/usr/bin/env zsh

set -euo pipefail

root="${0:A:h:h:h:h:h}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

accepts() {
    local message="$1"
    print -r -- "$message" > "$tmp/message"
    python3 "$root/scripts/hooks/check-commit-message.py" "$tmp/message" \
        || { print -u2 "FAIL: valid commit message was rejected: $message"; exit 1; }
}

rejects() {
    local message="$1" output
    print -r -- "$message" > "$tmp/message"
    if output="$(python3 "$root/scripts/hooks/check-commit-message.py" "$tmp/message" 2>&1)"; then
        print -u2 "FAIL: invalid commit message was accepted: $message"
        exit 1
    fi
    [[ "$output" == *'Commit blocked:'* ]] \
        || { print -u2 "FAIL: unexpected validation error: $output"; exit 1; }
}

accepts 'feat(tmux): add binding conflict checks'
accepts 'fix!: handle missing config'
accepts 'auto: dotfiles backup on 2026-12-11 03:00:00'
rejects 'update tmux keybinding check'
rejects 'auto: dotfiles backup'
rejects 'fix:'

print 'PASS: conventional and scheduled backup commit headers are accepted'
