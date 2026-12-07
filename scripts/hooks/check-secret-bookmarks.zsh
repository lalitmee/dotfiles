#!/usr/bin/env zsh
# Fail if any staged or checked open-bookmarks.json is not encrypted with ansible-vault.

set -euo pipefail

typeset -a candidates=()
if (( $# > 0 )); then
    candidates=("$@")
else
    while IFS= read -r line; do
        [[ -n "$line" ]] && candidates+=("$line")
    done < <(git diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)
fi

for path in "${candidates[@]}"; do
    [[ "${path:t}" == "open-bookmarks.json" ]] || continue

    first_line=""
    if git ls-files --error-unmatch -- "$path" >/dev/null 2>&1; then
        IFS= read -r first_line < <(git show ":$path" 2>/dev/null) || true
    elif [[ -f "$path" ]]; then
        IFS= read -r first_line < "$path" || true
    else
        continue
    fi

    if [[ "$first_line" != '$ANSIBLE_VAULT;'* ]]; then
        print -u2 "check-secret-bookmarks: $path is NOT ansible-vault encrypted!"
        print -u2 "Encrypt it before committing: ansible-vault encrypt $path"
        exit 1
    fi
done
