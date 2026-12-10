---
name: manage-bookmarks
description: Use when adding, editing, removing, syncing, or troubleshooting public or secret bookmarks in dotfiles or lalitmee.browse.
---

# Manage Bookmarks

Manage both **public** bookmarks (tracked in `dotfiles`) and **secret** bookmarks (`ansible-vault`-encrypted in `dotfiles`, decrypted on demand to `~/.config/omarchy/browse/`), wired into `lalitmee.browse`.

## Where Everything Lives

| Purpose                         | Path                                                    | Tracked in Git?                   |
| ------------------------------- | ------------------------------------------------------- | --------------------------------- |
| Public bookmarks                | `~/dotfiles/bookmarks/.config/bookmarks/bookmarks.json` | Yes (plaintext)                   |
| Secret bookmarks (vault)        | `~/dotfiles/bookmarks/vault/open-bookmarks.json`        | Yes (`$ANSIBLE_VAULT;` encrypted) |
| Secret bookmarks (runtime)      | `~/.config/omarchy/browse/open-bookmarks.json`          | No (`0600` plaintext)             |
| Sync helper                     | `~/dotfiles/bookmarks/sync-secret-bookmarks`            | Yes                               |
| `lalitmee.browse` config        | `~/.config/omarchy/browse/config.json`                  | No (`externalBookmarkFiles`)      |
| `lalitmee.browse` local starter | `~/.config/omarchy/browse/bookmarks.json`               | No (UI-managed global bookmarks)  |

> **CRITICAL:** Never write plaintext secret bookmarks anywhere inside `~/dotfiles/` (even temporarily). An hourly cron job (`cron/jobs.cron`) runs `git add --all && git commit` on `dotfiles`. Always edit `~/.config/omarchy/browse/open-bookmarks.json` (`0600`) or use `sync-secret-bookmarks edit`.

## Bookmark Entry Schema

Both `bookmarks.json` and `open-bookmarks.json` use:

```json
{
  "version": 1,
  "bookmarks": [
    {
      "title": "Example",
      "url": "https://example.com"
    },
    {
      "title": "Search Example",
      "url": "https://example.com/search?q={input}",
      "prompt": "Search keywords"
    }
  ]
}
```

- Only `http://` and `https://` URLs are accepted by `lalitmee.browse`.
- Include `"prompt"` when `"url"` contains `{input}` or `%s` placeholders.

## Workflows

### 1. Add, Edit, or Remove Public Bookmarks

1. Edit `~/dotfiles/bookmarks/.config/bookmarks/bookmarks.json`.
2. Validate JSON and check `lalitmee.browse` loads it cleanly:
   ```bash
   python3 ~/.config/omarchy/plugins/lalitmee.browse/bin/browse-helper.py sync \
     --external ~/dotfiles/bookmarks/.config/bookmarks/bookmarks.json \
     | python3 -c 'import json,sys; d=json.load(sys.stdin); print("count:", len(d["externalBookmarks"]), "warnings:", d["warnings"])'
   ```
3. Reload live overlay if running:
   ```bash
   ~/.config/omarchy/plugins/lalitmee.browse/bin/browse reload
   ```

### 2. Add, Edit, or Remove Secret Bookmarks

`ansible-vault` prompts for a password unless `ANSIBLE_VAULT_PASSWORD_FILE` is set. In non-interactive agent shells without `ANSIBLE_VAULT_PASSWORD_FILE`:

- If `~/.config/omarchy/browse/open-bookmarks.json` already exists, you can update it directly (`0600`) and then ask the user to run `~/dotfiles/bookmarks/sync-secret-bookmarks push`.
- If it does not exist, ask the user to run `~/dotfiles/bookmarks/sync-secret-bookmarks pull` (or `edit`) in their terminal.

Standard flow:

```bash
# Check vault & runtime state
~/dotfiles/bookmarks/sync-secret-bookmarks status

# 1. Pull latest decrypted copy to ~/.config/omarchy/browse/open-bookmarks.json (mode 0600)
~/dotfiles/bookmarks/sync-secret-bookmarks pull

# 2. Edit ~/.config/omarchy/browse/open-bookmarks.json (or use `sync-secret-bookmarks edit`)

# 3. Re-encrypt back into ~/dotfiles/bookmarks/vault/open-bookmarks.json
~/dotfiles/bookmarks/sync-secret-bookmarks push

# 4. Reload lalitmee.browse
~/.config/omarchy/plugins/lalitmee.browse/bin/browse reload
```

## Verification & Safety Checks

Before finishing any bookmark change:

1. Confirm `~/dotfiles/bookmarks/vault/open-bookmarks.json` starts with `$ANSIBLE_VAULT;` (never plaintext).
2. Confirm `~/.config/omarchy/browse/open-bookmarks.json` has `0600` permissions if present.
3. Run the hook/sync tests when modifying scripts or hooks:
   ```bash
   bash ~/dotfiles/scripts/test/security/test_secret_bookmarks_hook.sh
   bash ~/dotfiles/scripts/test/security/test_sync_secret_bookmarks.sh
   ```
4. Never commit or push `dotfiles` changes without explicit user approval.
