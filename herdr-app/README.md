# Herdr app

Public-safe Herdr desktop preferences, managed with GNU Stow.

## Included files

- `settings.json`: appearance, font, sound and zoom preferences.
- `keys.json`: UI, terminal and custom worktree keybindings.
- `mods/worktree-keys/main.js`: keyboard entry points for the worktree dialogs.
- `layouts/lalitmee-main.json`: personal main interface layout and selected theme.
- `themes/cobalt2.json`: terminal palette and interface colors based on the
  repository's Omarchy Cobalt2 palette (lalitmee/cobalt2.nvim, MIT).

## Apply

From the dotfiles repository root:

```bash
stow --no-folding --target="$HOME" herdr-app
herdr-app do layout.switch --name lalitmee-main
herdr-app do app.theme --name cobalt2
```

Back up conflicting existing files outside the repository before linking.
Do not use `stow --adopt`: it could import private local content.
Herdr live-reloads settings, keybindings and layouts.

## Tmux-style keybindings on any layout

`keys.json` routes many bindings to the `tmux-bridge` and `worktree-keys` mods.
Herdr only runs a mod when that layout mounts it (typically a 1px root row block).

The tracked `main` and `lalitmee-main` layouts both include `tmux-bridge` and
`worktree-keys` mounts, so tmux-like chords work with the current shipped
sheet UI. If you duplicate or edit a layout, copy those two blocks into the
root `children` array or the bindings in `keys.json` will not fire.

Worktree shortcuts (same mod mount):

- `Ctrl+Alt+N`: New worktree dialog.
- `Ctrl+Alt+O`: Open worktree dialog.

Validate mods with `herdr-app check "$HOME/.config/herdr-app/mods/tmux-bridge"`.

## Privacy boundary

The package `.gitignore` denies new files by default, allowing only the
reviewed configuration and custom mod files above and this package's documentation/ignore files.
Runtime directories remain real directories, not symlinks into this repository.
Do not copy the entire Herdr config directory or force-add ignored files.

Never track telemetry, logs, sockets, IDs, installation metadata, window/session
state, shared/view state, workspace contents, credentials or app-managed mods.
Layouts and keybindings can contain paths or shell commands: review future edits
before staging. Settings can gain new fields; the file allowlist does not prevent
sensitive values being added inside an allowed file. Review diffs before publishing.

Both `layouts/main.json` and `layouts/lalitmee-main.json` are tracked copies of
the current default UI plus the shortcut mod mounts. After a Herdr upgrade,
diff the app's shipped `main` layout against `layouts/main.json` and merge any
UI changes while keeping the `worktree-keys` and `tmux-bridge` blocks. If Herdr
rewrites `~/.config/herdr-app/layouts/main.json` on update, relink from Stow or
use `layout.switch --name lalitmee-main` as a stable alias with the same tree.
