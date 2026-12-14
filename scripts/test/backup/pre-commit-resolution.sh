#!/usr/bin/env bash

# Regression test for the backup commit preparation path.
#
# Cron starts with PATH=/usr/bin:/bin:/usr/sbin:/sbin, so tools installed into
# ~/.local/bin or ~/Library/Python/<version>/bin are invisible. A hardcoded
# fallback path previously made every dotfiles backup fail with:
#   repo.sh: line 99: ~/.local/bin/pre-commit: No such file or directory

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
BACKUP_SCRIPT="$REPO_ROOT/scripts/backup/repo.sh"
CRON_PATH="/usr/bin:/bin:/usr/sbin:/sbin"
TMP_ROOT="$(mktemp -d)"
failures=0

cleanup() {
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    failures=$((failures + 1))
}

pass() {
    printf 'ok: %s\n' "$1"
}

# repo.sh runs its backup flow at the top level, so only the functions are
# extracted rather than sourcing the whole file.
extract_functions() {
    awk '
        /^(resolve_pre_commit|prepare_commit)\(\) \{/ { capture = 1; depth = 0 }
        capture {
            print
            depth += gsub(/\{/, "{") - gsub(/\}/, "}")
            if (depth == 0 && /\}/) { capture = 0 }
        }
    ' "$BACKUP_SCRIPT"
}

make_stub() {
    local path="$1"
    mkdir -p "$(dirname "$path")"
    printf '#!/bin/sh\n# stub pre-commit for %s\nexit 0\n' "$path" > "$path"
    chmod +x "$path"
}

# Resolve pre-commit and print the chosen command.
resolve_in() {
    local home="$1"
    local path="$2"

    env -i HOME="$home" PATH="$path" REPO_NAME=dotfiles /bin/bash -c "
        set -euo pipefail
        eval \"\$(cat '$TMP_ROOT/functions.sh')\"
        if resolve_pre_commit; then
            printf '%s' \"\${PRE_COMMIT_CMD[*]}\"
        else
            exit 1
        fi
    "
}

extract_functions > "$TMP_ROOT/functions.sh"
if [[ ! -s "$TMP_ROOT/functions.sh" ]]; then
    fail "could not extract resolve_pre_commit and prepare_commit from repo.sh"
    exit 1
fi

# Case 1: pre-commit already on PATH wins.
stub_bin="$TMP_ROOT/case1/bin"
make_stub "$stub_bin/pre-commit"
resolved="$(resolve_in "$TMP_ROOT/case1-home" "$stub_bin:$CRON_PATH")" || resolved=""
[[ "$resolved" == "$stub_bin/pre-commit" ]] \
    && pass "resolves pre-commit from PATH" \
    || fail "expected PATH pre-commit, got '${resolved:-<none>}'"

# Case 2: pip user bin directory is found when PATH lacks it. The fake HOME
# isolates this from the real machine's install.
pip_bin="$TMP_ROOT/case2-home/Library/Python/9.9/bin"
make_stub "$pip_bin/pre-commit"
resolved="$(resolve_in "$TMP_ROOT/case2-home" "$CRON_PATH")" || resolved=""
[[ "$resolved" == "$pip_bin/pre-commit" ]] \
    && pass "resolves pre-commit from pip user bin directory" \
    || fail "expected pip user-bin pre-commit, got '${resolved:-<none>}'"

# Case 3: a higher Python version directory without pre-commit is skipped.
# The real machine has ~/Library/Python/3.12/bin but pre-commit lives in 3.9.
mkdir -p "$TMP_ROOT/case3-home/Library/Python/3.12/bin"
make_stub "$TMP_ROOT/case3-home/Library/Python/3.9/bin/pre-commit"
resolved="$(resolve_in "$TMP_ROOT/case3-home" "$CRON_PATH")" || resolved=""
[[ "$resolved" == "$TMP_ROOT/case3-home/Library/Python/3.9/bin/pre-commit" ]] \
    && pass "skips Python versions without an installed pre-commit" \
    || fail "expected the installed pre-commit, got '${resolved:-<none>}'"

# Case 4: prepare_commit stages changes and succeeds under a cron-like PATH.
# This reproduces the exact failure mode from the backup logs.
work_repo="$TMP_ROOT/commit-repo"
mkdir -p "$work_repo"
git -C "$work_repo" init -q
git -C "$work_repo" config user.name "Backup Test"
git -C "$work_repo" config user.email "backup-test@example.com"
printf 'repos:\n  - repo: local\n    hooks:\n      - id: trivial\n        name: trivial\n        entry: /usr/bin/true\n        language: system\n        always_run: true\n        pass_filenames: false\n        stages: [pre-commit, manual]\n' \
    > "$work_repo/.pre-commit-config.yaml"
printf 'sample\n' > "$work_repo/sample.txt"

if env -i HOME="$HOME" PATH="$CRON_PATH" REPO_NAME=dotfiles /bin/bash -c "
    set -euo pipefail
    cd '$work_repo'
    eval \"\$(cat '$TMP_ROOT/functions.sh')\"
    prepare_commit
" > "$TMP_ROOT/prepare.out" 2>&1; then
    staged_files="$(git -C "$work_repo" diff --cached --name-only)"
    if [[ "$staged_files" == *"sample.txt"* ]]; then
        pass "prepare_commit stages changes under a cron-like PATH"
    else
        fail "prepare_commit succeeded but staged nothing"
    fi
else
    fail "prepare_commit failed under a cron-like PATH"
    sed 's/^/    /' "$TMP_ROOT/prepare.out"
fi

if [[ $failures -gt 0 ]]; then
    printf '\n%d check(s) failed\n' "$failures" >&2
    exit 1
fi

printf '\nall checks passed\n'
