# Bookmarks & Encrypted Secret Bookmarks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `~/dotfiles/bookmarks/.config/bookmarks/bookmarks.json` to `lalitmee.browse` as an external bookmark file, create an `ansible-vault`-encrypted `open-bookmarks.json` for secret URLs, provide a sync helper, and enforce a pre-commit guard so `open-bookmarks.json` can never be committed unencrypted.

**Architecture:** `lalitmee.browse` reads `externalBookmarkFiles` from `~/.config/omarchy/browse/config.json` and parses `.json` files directly. We keep the encrypted `open-bookmarks.json` outside the stow tree at `~/dotfiles/bookmarks/vault/open-bookmarks.json`, decrypt it on demand to `~/.config/omarchy/browse/open-bookmarks.json` (`0600`) via `~/dotfiles/bookmarks/sync-secret-bookmarks`, and guard commits with a local `pre-commit` hook that verifies any staged `open-bookmarks.json` starts with `$ANSIBLE_VAULT;`.

**Tech Stack:** Bash/Zsh, Python 3, `ansible-vault`, `pre-commit`, `lalitmee.browse` (`browse-helper.py`).

---

### Task 1: Wire `bookmarks.json` into `lalitmee.browse`

**Files:**

- Modify: `/home/lalitmee/.config/omarchy/browse/config.json`

- [ ] **Step 1: Update `externalBookmarkFiles` in `~/.config/omarchy/browse/config.json`**
      Add `/home/lalitmee/dotfiles/bookmarks/.config/bookmarks/bookmarks.json` to `externalBookmarkFiles`.
- [ ] **Step 2: Verify `lalitmee.browse` helper parses it cleanly**
      Run: `python3 /home/lalitmee/.config/omarchy/plugins/lalitmee.browse/bin/browse-helper.py sync --external /home/lalitmee/dotfiles/bookmarks/.config/bookmarks/bookmarks.json`
      Expected: Exit 0, `externalBookmarks` populated, no warnings about `bookmarks.json`.

### Task 2: Add pre-commit hook and `.gitignore` guard

**Files:**

- Create: `/home/lalitmee/dotfiles/scripts/hooks/check-secret-bookmarks.zsh`
- Modify: `/home/lalitmee/dotfiles/.pre-commit-config.yaml`
- Modify: `/home/lalitmee/dotfiles/.gitignore`
- Test: `/home/lalitmee/dotfiles/scripts/test/security/test_secret_bookmarks_hook.sh`

- [ ] **Step 1: Write failing test for `check-secret-bookmarks.zsh`**
      Test that:
  1. Staging or checking an unencrypted `open-bookmarks.json` fails with non-zero exit.
  2. Staging or checking an `$ANSIBLE_VAULT;1.1;AES256` file passes with exit 0.
- [ ] **Step 2: Run test to verify it fails**
      Run: `bash /home/lalitmee/dotfiles/scripts/test/security/test_secret_bookmarks_hook.sh`
      Expected: FAIL (hook does not exist yet).
- [ ] **Step 3: Implement `check-secret-bookmarks.zsh`, update `.pre-commit-config.yaml` and `.gitignore`**
      Check both staged git index content (`git show :$path`) and any passed filenames so unencrypted staged changes are always caught.
- [ ] **Step 4: Run test to verify it passes**
      Run: `bash /home/lalitmee/dotfiles/scripts/test/security/test_secret_bookmarks_hook.sh`
      Expected: PASS.

### Task 3: Create `sync-secret-bookmarks` helper script and test it

**Files:**

- Create: `/home/lalitmee/dotfiles/bookmarks/sync-secret-bookmarks`
- Test: `/home/lalitmee/dotfiles/scripts/test/security/test_sync_secret_bookmarks.sh`

- [ ] **Step 1: Write failing test for `sync-secret-bookmarks`**
      Using a temp directory and a temporary vault password file, test:
  1. `init` creates an `$ANSIBLE_VAULT;`-encrypted `open-bookmarks.json`.
  2. `pull` decrypts it to the runtime path with `0600` permissions and adds the path to `externalBookmarkFiles` in `config.json`.
  3. `push` re-encrypts a modified runtime JSON back to the vault file.
  4. `browse-helper.py sync --external <runtime-path>` parses the decrypted file cleanly.
- [ ] **Step 2: Run test to verify it fails**
      Run: `bash /home/lalitmee/dotfiles/scripts/test/security/test_sync_secret_bookmarks.sh`
      Expected: FAIL.
- [ ] **Step 3: Implement `/home/lalitmee/dotfiles/bookmarks/sync-secret-bookmarks`**
      Support `init`, `pull`, `edit`, `push`, and `status`, respecting `BOOKMARKS_VAULT_FILE`, `BOOKMARKS_RUNTIME_FILE`, `BROWSE_CONFIG_FILE`, and `ANSIBLE_VAULT_PASSWORD_FILE` overrides for clean testing and flexibility.
- [ ] **Step 4: Run test to verify it passes**
      Run: `bash /home/lalitmee/dotfiles/scripts/test/security/test_sync_secret_bookmarks.sh`
      Expected: PASS.
