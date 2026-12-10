#!/usr/bin/env bash
set -euo pipefail

HOOK="/home/lalitmee/dotfiles/scripts/hooks/check-secret-bookmarks.zsh"
TMP_REPO="$(mktemp -d)"
trap 'rm -rf "$TMP_REPO"' EXIT

git -C "$TMP_REPO" init -q
mkdir -p "$TMP_REPO/bookmarks/vault"

# 1. Unencrypted staged file must fail
printf '{"version": 1, "bookmarks": []}\n' > "$TMP_REPO/bookmarks/vault/open-bookmarks.json"
git -C "$TMP_REPO" add bookmarks/vault/open-bookmarks.json

if (cd "$TMP_REPO" && "$HOOK" bookmarks/vault/open-bookmarks.json > /dev/null 2>&1); then
    echo "FAIL: hook allowed unencrypted open-bookmarks.json" >&2
    exit 1
fi

# 2. Ansible-vault encrypted staged file must pass
printf '$ANSIBLE_VAULT;1.1;AES256\n303132\n' > "$TMP_REPO/bookmarks/vault/open-bookmarks.json"
git -C "$TMP_REPO" add bookmarks/vault/open-bookmarks.json

if ! (cd "$TMP_REPO" && "$HOOK" bookmarks/vault/open-bookmarks.json > /dev/null 2>&1); then
    echo "FAIL: hook rejected valid ansible-vault header" >&2
    exit 1
fi

echo "PASS: test_secret_bookmarks_hook"
