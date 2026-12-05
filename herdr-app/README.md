# Herdr app

Public-safe Herdr desktop preferences, managed with GNU Stow.

## Included files

- `settings.json`: appearance, font, sound and zoom preferences.
- `keys.json`: UI, terminal and custom worktree keybindings.
- `mods/worktree-keys/main.js`: keyboard entry points for the worktree dialogs.
- `mods/tmux-copy-mode/`: persistent keyboard copy-mode controller and status strip.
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

### Clipboard, last-tab navigation, and positioning

- `Ctrl+A ]`: paste the **system clipboard** into the original terminal (not a
  tmux paste buffer).
- `Ctrl+A y`: copy the line at the terminal program's cursor, then clear the
  temporary selection. This is not the last output line or a shell-command parser.
- `Ctrl+A Y`: copy the working directory reported when the leader opened,
  without shell quoting or a trailing newline.
- `Ctrl+Shift+A`: select all terminal output, ready for `Ctrl+Shift+C`.
- `Ctrl+A a`: toggle between the current and previous tab **within this space**.
  Pane changes do not change the previous tab. Switch tabs once after startup or
  a bridge reload to establish a pair; tab history is kept in memory only.
- `Ctrl+A .`: move the original tab to a 1-based position. Type a listed number
  and Enter, or click a row. Multi-digit positions are supported.
- `Ctrl+A q`: choose a numbered pane to swap with the original pane. Numbers
  and pane IDs stay fixed while the picker is open; moved/closed panes are refused.
- `Ctrl+A {` / `Ctrl+A }`: swap with the previous/next pane in this tab's pane
  order, wrapping at either end.

Both numeric prompts support Backspace and Escape / `q` to cancel. They never
send typed numbers to a terminal. `Ctrl+A a` replaces its old generic history-back
behavior; `Ctrl+A ;` and Alt+, / Alt+. keep the existing pane-focus history.
Alt+Shift+H/J/K/L directional pane swaps and the `j/J/r` prefix bindings are unchanged.

Clipboard operations capture the source terminal before the leader opens. They
refuse missing terminals or unsafe focus restoration instead of copying/pasting
through an unrelated focused terminal. Line copying replaces the native text
selection; directory copying does not change focus or the terminal's selection.

Regression tests (isolated host adapter; no real clipboard writes):

```bash
node scripts/test/herdr/shortcuts.mjs
```

### Keyboard copy mode

Enter with `Ctrl+A [` or `Ctrl+A Enter`; `Ctrl+A PageUp` enters and moves up
one page. The leader menu advertises all three entries. A small floating status
strip owns the keyboard while the original terminal stays visible. No shell
commands, temporary scrollback files, or tmux backend are involved.

- Move: `h/j/k/l`, arrows, or Backspace (left).
- Line start/end: `0` / `$`, Home / End.
- History start/end: `g` / `G`.
- Page up/down: PageUp / PageDown or `Ctrl+B` / `Ctrl+F`.
- Half-page up/down: `Ctrl+U` / `Ctrl+D`.
- Scroll the viewport without moving the cursor: `K` / `J`, `Ctrl+Y` / `Ctrl+E`.
- Start/toggle character selection: `v` or Space. Line selection: `V`.
- Exchange the selection's anchor and moving end: `o`.
- Discard the visual selection, keeping a one-cell navigation cursor: `Ctrl+[`.
- Copy to the system clipboard and exit: `y` or Enter.
- Exit without copying: Escape, `q`, `i`, or `Ctrl+C`.
- Prefix a motion with a count, such as `12k` (counts capped at 999; at most
  1,000 movement steps per event).

Navigation uses a one-cell native selection as its cursor; `v`/`V` extends it
from a fixed anchor. Copying without a visual selection copies that cursor cell.
Normal copy/exit returns to live output. Clicking elsewhere or opening another
UI ends the mode without reclaiming keyboard focus. Selection is also cleared
on external dismissal or layout change. On alternate screens (Vim, less, etc.),
selection works on that screen only: there is no scrollback to page through.

Requires the Herdr selection APIs present in 0.1.20. Word motions, rectangular
selection, integrated vi-style search, and tmux's multiple paste buffers are not
implemented. Terminal search remains available outside copy mode with
`Ctrl+Shift+F`.

Focused regression tests (no GUI or clipboard writes):

```bash
node scripts/test/herdr/copy-mode.mjs
```

Runtime checks:

```bash
herdr-app check "$HOME/.config/herdr-app/mods/tmux-copy-mode"
herdr-app check "$HOME/.config/herdr-app/mods/tmux-leader"
herdr-app check "$HOME/.config/herdr-app/mods/tmux-bridge"
```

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
