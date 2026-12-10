#!/usr/bin/env bash
set -euo pipefail

SYNC_BIN="/home/lalitmee/dotfiles/bookmarks/sync-secret-bookmarks"
HELPER="/home/lalitmee/.config/omarchy/plugins/lalitmee.browse/bin/browse-helper.py"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PW_FILE="$TMP_DIR/vault.pass"
printf 'test-passphrase-for-ci\n' > "$PW_FILE"
chmod 600 "$PW_FILE"

export BOOKMARKS_VAULT_FILE="$TMP_DIR/dotfiles/bookmarks/vault/open-bookmarks.json"
export BOOKMARKS_RUNTIME_FILE="$TMP_DIR/runtime/open-bookmarks.json"
export BROWSE_CONFIG_FILE="$TMP_DIR/runtime/config.json"
export ANSIBLE_VAULT_PASSWORD_FILE="$PW_FILE"

mkdir -p "$TMP_DIR/runtime"
printf '{"version": 1, "externalBookmarkFiles": []}\n' > "$TMP_DIR/runtime/config.json"

# 1. init
"$SYNC_BIN" init
grep -q '^\$ANSIBLE_VAULT;' <<< "$(head -n 1 "$BOOKMARKS_VAULT_FILE")"

# 2. pull
"$SYNC_BIN" pull
[[ -f "$BOOKMARKS_RUNTIME_FILE" ]]
PERMS="$(stat -c '%a' "$BOOKMARKS_RUNTIME_FILE")"
[[ "$PERMS" == "600" ]]

# Verify config.json has runtime file registered once
python3 - "$BROWSE_CONFIG_FILE" "$BOOKMARKS_RUNTIME_FILE" << 'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
assert cfg["externalBookmarkFiles"] == [sys.argv[2]], cfg["externalBookmarkFiles"]
PY

# 3. push after modifying runtime file
cat > "$BOOKMARKS_RUNTIME_FILE" << 'JSON'
{
  "version": 1,
  "bookmarks": [
    {
      "title": "Secret Internal Portal",
      "url": "https://internal.example.com"
    }
  ]
}
JSON
"$SYNC_BIN" push
grep -q '^\$ANSIBLE_VAULT;' <<< "$(head -n 1 "$BOOKMARKS_VAULT_FILE")"

rm -f "$BOOKMARKS_RUNTIME_FILE"
"$SYNC_BIN" pull
grep -q 'Secret Internal Portal' "$BOOKMARKS_RUNTIME_FILE"

# 4. browse-helper.py parses it
python3 "$HELPER" sync --external "$BOOKMARKS_RUNTIME_FILE" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert any(b.get("title") == "Secret Internal Portal" for b in d["externalBookmarks"]), d
assert not [w for w in d["warnings"] if "open-bookmarks.json" in w], d["warnings"]
'

echo "PASS: test_sync_secret_bookmarks"
