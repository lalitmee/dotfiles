# Script Test Catalog

Run focused tests from the repository root. These are standalone scripts; there is no shared test runner.

## Focused tests

### Antigravity

| Target                | Behavior covered                                                                                                                                                   | Command                                    |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------ |
| Antigravity installer | Option parsing, version check, local archive installation, download upgrade, no-op when up-to-date, force re-install, sandbox permissions, and desktop integration | `zsh scripts/test/antigravity/install.zsh` |

### Backup

| Target             | Behavior covered                                                                                                                          | Command                                             |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| Backup commit prep | pre-commit resolution from PATH, from the pip user bin directory, skipping Python versions without it, and staging under a cron-like PATH | `bash scripts/test/backup/pre-commit-resolution.sh` |

### Ghostty

| Target          | Behavior covered                                                                                                 | Command                                |
| --------------- | ---------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| Ghostty updater | Progress, up-to-date check, interactive exit, verified installation, rollback preservation, and checksum failure | `zsh scripts/test/ghostty/install.zsh` |

### Herdr

- Clipboard/navigation/positioning shortcuts: captured-terminal paste and line/
  directory copy, deferred native selection/focus, safe failure/cleanup, independent
  per-space last-tab pairs and stale-ID pruning, explicit tab movement, wrapped
  pane swaps, numeric prompt validation/cancellation, stable picker IDs, actual
  leader dispatch/rendering, non-rendered bridge observation/handoffs, serialized
  native actions, and key-conflict/preserved-binding checks:
  `node scripts/test/herdr/shortcuts.mjs`.
  Uses an isolated host adapter; does not launch a GUI or modify the clipboard.
- Keyboard copy mode: entry at the current viewport/cursor, character/line
  selection, reversed endpoints, counted and bounded movement, paging,
  alternate-screen behavior, scroll-only keys, captured-terminal targeting,
  copy/cancel/focus-loss cleanup, check-mode safety, and unique leader entries:
  `node scripts/test/herdr/copy-mode.mjs`.
  Uses an isolated host adapter; does not launch a GUI or modify the clipboard.
  Interactive keyboard dispatch and native selection rendering require a live
  Herdr smoke test.

### Rex

- Native tab movement: final position, same-position no-op, stable session IDs,
  cancellation, stale tabs and failure without navigation:
  `lua scripts/test/rex/tab-movement.lua`.

- URL picker: extraction, punctuation and balanced brackets, deduplication,
  source-pane capture with soft-wrap joining, open/copy actions, cancellation,
  malformed output and command failures without opening a browser or changing
  the clipboard: `python3 scripts/test/rex/url-picker.py`.
- Session picker connection: existing CLI precedence, bundled macOS CLI fallback,
  immediate switching, bounded typing-refusal retries,
  fixed client/target, ANSI and gum selections, single directory-session creation,
  and visible failures without contacting a real Rex server:
  `python3 scripts/test/rex/session-connect.py`.
- Native selectors: shared session/zoxide parsing, deduplication and item cap,
  folder-name titles, home-relative subtitles with unchanged absolute targets,
  app switching for existing, created and floating windows, nonblocking key/palette
  activation (including queue failure), acknowledged external activation, retry and
  fallback behaviour, project discovery (including worktrees), typed directory input,
  cross-session tab IDs, native tab naming, cancellation, failure handling,
  platform action selection (macOS and Linux), and shortcut assignments with a mocked Rex API:
  `lua scripts/test/rex/native-picker.lua`
  (with Neovim's Lua runtime when no `lua` is installed: `nvim -l scripts/test/rex/native-picker.lua`).
- Window activation bridge: client resolution happening once, both session and
  window IDs being sent, falling back to the session's active window, retrying a
  transient refusal but not a permanent error, staying silent when no app is
  connected, and `new-tab.sh` keeping `--json` in the options rather than the
  command, all without contacting a real Rex server:
  `python3 scripts/test/rex/activate.py`.

Native Rex shortcuts (server-side paths and tools on both macOS and Linux):

- `C-a o` / `C-a C-o`: sessions and zoxide directories.
- `C-a Tab`: tabs across sessions, searchable by tab and session names.
- `C-a N` / `C-a U`: projects under `~/Projects` (Git markers at most three levels
  deep), or type an absolute directory / `~/path` to create and select a session.
- `C-b n`: new named tab in the current session.
- `Alt-u`: fuzzy-pick printed HTTP(S) URLs from the source pane's screen and
  scrollback; Enter opens, Ctrl-Y copies through OSC 52, Escape cancels.
  Requires `python3` and `fzf`; hidden OSC 8 targets are not extracted.
- `Alt-e`: open captured scrollback in Neovim for Flash jumps and visual copying.
- Terminal fallbacks: `C-a Alt-Shift-o` (fzf sessions), `C-a Alt-o` (gum sessions),
  `C-a Alt-Tab` (fzf tabs, with foreground-command/process metadata).

Project discovery requires `fd`; the tab picker uses the server's Rex CLI.
A work-Mac smoke test is still needed for switching, creating, cancelling, and
focus restoration. Unsupported native prompts log a warning rather than silently
creating an unnamed session/tab; use the explicit terminal fallbacks instead.

### Zsh

| Target               | Behavior covered                                                                                                                                                               | Command                                   |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------- |
| Tmux autostart guard | Skips tmux autostart in Antigravity, ChatGPT, T3 Code, Claude, Codex, OpenCode, Cursor, Windsurf, Herdr, Rex, and Pi via env vars and process ancestry without false positives | `zsh scripts/test/zsh/tmux-autostart.zsh` |

### Neovim

- Snippet keymaps: real LuaSnip forward/backward jumps in Insert and Select modes,
  both LuaSnip/Supermaven setup orders, Blink preset conflicts, and preserved AI
  accept/dismiss shortcuts. Requires the locally installed LuaSnip, Blink, and
  Supermaven plugins; the cloud agent is stubbed and no source is sent:
  `nvim --headless -u NONE -l scripts/test/nvim/snippet-keymaps.lua`.

### Omarchy

- App scratchpads: lazy launches, rapid-summon duplicate prevention, browser routing,
  existing-window adoption, and bindings (including Discord, WhatsApp web, and ZapFast):
  `lua scripts/test/omarchy/scratchpads.lua`.
- Autostart: scratchpad exclusion, restored-window detection, physical-monitor workspace
  bindings, and repeated-start protection without launching real apps:
  `lua scripts/test/omarchy/autostart.lua`.

### Tmux

| Target                  | Behavior covered                                                                                                                                                                        | Command                                             |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| Global worktree manager | Config, multi-root discovery, actions, create picker, and interface (`all` runs all suites)                                                                                             | `zsh scripts/test/tmux/worktree/manager.zsh all`    |
| Worktree dependencies   | Dependency detection and launch behavior                                                                                                                                                | `zsh scripts/test/tmux/worktree/dependencies.zsh`   |
| Worktree command flows  | Git worktree command flows                                                                                                                                                              | `zsh scripts/test/tmux/worktree/flows.zsh`          |
| Worktree setup runner   | Setup success and failure behavior                                                                                                                                                      | `zsh scripts/test/tmux/worktree/setup-runner.zsh`   |
| Workmux palette         | Palette behavior                                                                                                                                                                        | `zsh scripts/test/tmux/workmux/palette.zsh`         |
| Workmux server palette  | Node server-script discovery, project-type detection, and direct-key resolution                                                                                                         | `zsh scripts/test/tmux/workmux/server-runner.zsh`   |
| File picker             | Tmux file-picker argument handling                                                                                                                                                      | `zsh scripts/test/tmux/file-picker.zsh`             |
| Sesh folder startup     | New folder sessions launch Neovim and OpenCode; existing and non-folder selections retain their behavior                                                                                | `zsh scripts/test/tmux/sesh/startup.zsh`            |
| Tmux installer          | Installer behavior                                                                                                                                                                      | `zsh scripts/test/tmux/install.zsh`                 |
| Tmux update checker     | Update-check behavior                                                                                                                                                                   | `zsh scripts/test/tmux/update-check.zsh`            |
| Native tmux config      | Private-socket startup, binding changes relative to defaults, stubbed TPM startup, status formats, and Cobalt2 colors                                                                   | `zsh scripts/test/tmux/config.zsh`                  |
| Truecolor detection     | Real Gum RGB output for Foot/Ghostty terminal types inside/outside private tmux servers, with plain redirected output                                                                   | `python3 scripts/test/tmux/truecolor.py`            |
| Message/command bar     | Full-width background fill and command-mode style selection, with Cobalt2 and Omarchy palettes on a private socket                                                                      | `python3 scripts/test/tmux/message-bar.py`          |
| Window index mover      | Reorders windows to the typed index (others shift, indices stay contiguous), compacts existing gaps, follows the moved window, rejects invalid/out-of-range input                       | `zsh scripts/test/tmux/move-window-index.sh`        |
| Window switcher         | Real tmux/fzf selection across linked sessions, no-match handling, column labels, and Escape cancellation on a private socket                                                           | `python3 scripts/test/tmux/window-switcher.py`      |
| Keybinding search       | Cold startup, literal source lookup, aligned counts/colors, width-limited entry-key wrapping, real-fzf Ctrl-T browsing, continuation-row drill-down, and Shift-Tab return               | `python3 scripts/test/tmux/search-keybindings.py`   |
| AI window launcher      | Multiline input, empty/direct names, naming handoff to one reusable window, isolated-server window-switch regression, 20-second naming fallback, prompt delivery guard, and tmux status | `zsh scripts/test/tmux/ai/launcher.zsh`             |
| AI chat session adapter | OpenCode, Codex, and Pi session selection and first user prompt retrieval from isolated fixtures; unsupported Claude access fails closed                                                | `python3 scripts/test/tmux/ai/chat-sessions.py`     |
| AI chat window renamer  | Session picker, AGY manual fallback, naming validation, cancellation, timeout, success auto-close, failure retention, prompt safety, stable tmux target, and isolated binding load      | `zsh scripts/test/tmux/ai/rename-chat.zsh`          |
| AI update launcher      | Restores stderr after prompt setup in automatic, interactive, and default update modes                                                                                                  | `python3 scripts/test/tmux/ai/update-launch.py`     |
| AI update spinner       | Full-width temporary progress box and command exit status                                                                                                                               | `TMUX= zsh scripts/test/tmux/ai/update-spinner.zsh` |
| AI update dispatch      | Routes mise-managed, non-mise, node-only mise, and shadowed PATH tools, and surfaces failure output                                                                                     | `zsh scripts/test/tmux/ai/update-dispatch.zsh`      |

Run an individual manager suite with one of these exact commands:

```bash
zsh scripts/test/tmux/worktree/manager.zsh discovery
zsh scripts/test/tmux/worktree/manager.zsh actions
zsh scripts/test/tmux/worktree/manager.zsh interface
zsh scripts/test/tmux/worktree/manager.zsh colors
```

### Git

| Target               | Behavior covered                                                                                | Command                                       |
| -------------------- | ----------------------------------------------------------------------------------------------- | --------------------------------------------- |
| Commit message guard | Accepts Conventional Commit headers and the automated backup header, rejects malformed messages | `zsh scripts/test/bin/git/commit-message.zsh` |

### User commands

| Target                                       | Behavior covered                                                                                         | Command                                                  |
| -------------------------------------------- | -------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| Workmux agent palette                        | Agent discovery, priority ordering, index/mnemonic resolution, and formatting                            | `zsh scripts/test/bin/workmux-agent-palette/palette.zsh` |
| Bluetooth audio command                      | Audio sink selection                                                                                     | `zsh scripts/test/bin/bluetooth/audio-selection.zsh`     |
| Process killer                               | Port/process table merge, details view, kill guards, and SIGTERM/SIGKILL escalation                      | `zsh scripts/test/bin/process/kill-flow.zsh`             |
| Git email guard                              | Rejects unexpected author and committer identities                                                       | `zsh scripts/test/bin/git/email-guard.zsh`               |
| Gum input styling                            | Input/write palette, custom hints, password/flag forwarding, stdin/stdout preservation, and cancellation | `python3 scripts/test/bin/gum/input.py`                  |
| Gum quote styling                            | Cobalt2 fallback, optional palette, explicit colors, and inherited background cleanup                    | `python3 scripts/test/bin/gum/style.py`                  |
| Workmux palette colors                       | Real Gum agent/history and server rendering preserves RGB row colors without inherited backgrounds       | `python3 scripts/test/bin/gum/palettes.py`               |
| Node global packages sync                    | Installs all packages from `node/global-packages.txt` for the active Node version                        | `zsh scripts/node/sync-global-packages.zsh`              |
| Node global packages sync (specific version) | Installs all packages for a given fnm-managed Node version                                               | `zsh scripts/node/sync-global-packages.zsh --version 22` |

## Validators and security checks

- Tmux binding conflicts and help coverage:
  `python3 scripts/test/tmux/keybinding-help.py`. Uses tmux's parser and an
  isolated socket. The regression fixture checks overwrites, missing rows, and
  stale rows with `python3 scripts/test/tmux/keybinding-help.py --self-test`.

- Excalidraw pilot scenes and reciprocal arrow bindings: `python3 skills/excalidraw-diagrams/scripts/validate_scene.py skills/excalidraw-diagrams/examples/*.excalidraw`. Regression mode: `python3 skills/excalidraw-diagrams/scripts/validate_scene.py --self-test`. Static checks do not replace editor movement tests.

- tuicr theme selection, argument forwarding, fallback and safe/idempotent hook:
  `python3 scripts/test/config/tuicr-theme.py`. Also validates native template
  rendering when the local Omarchy renderer is installed.

| Target                   | Behavior covered                                                                                                                          | Command                                               |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| Settings                 | Validate settings configuration                                                                                                           | `bash scripts/test/config/settings.sh`                |
| Omarchy agents           | Isolated, idempotent Stow; preserve system skills/themes and local Codex config; validate shared skills, hooks, and disabled integrations | `python3 scripts/test/config/omarchy-agents.py`       |
| Portable theme fallbacks | Missing/present fzf and popup palettes, stale bat paths, mocked Neovim selection, delta includes, and tmux overlay order                  | `python3 scripts/test/config/theme-fallbacks.py`      |
| Linear MCP               | Validate Linear MCP configuration                                                                                                         | `bash scripts/test/config/linear-mcp.sh`              |
| Gitleaks pre-commit      | Exercise secret-blocking hooks in a temporary repository                                                                                  | `python3 scripts/test/security/gitleaks-precommit.py` |
| Installed environment    | Verify installation tools and configuration                                                                                               | `bash scripts/test/install/verify.sh`                 |

## Docker installation harness

The Docker harness tests installation phases in an isolated Ubuntu 24.04 container. From the repository root:

```bash
./scripts/test/install/docker.sh setup
./scripts/test/install/docker.sh phase 0    # Base system
./scripts/test/install/docker.sh phase 1    # i3 core
./scripts/test/install/docker.sh phase 2    # i3 enhanced
./scripts/test/install/docker.sh phase 3    # System foundation
./scripts/test/install/docker.sh phase 4    # Development core
./scripts/test/install/docker.sh phase 5    # Productivity
./scripts/test/install/docker.sh phase 6    # Desktop apps
./scripts/test/install/docker.sh phase 7    # Config stowing
./scripts/test/install/docker.sh phase 8    # Final setup
./scripts/test/install/docker.sh full
./scripts/test/install/docker.sh validate
```

Available commands: `setup`, `phase <0-8>`, `full`, `validate`, `enter`, `cleanup`, `reset`, and `status`. Run `full` only when you intend to test the complete installer inside Docker.

To enter the container for manual checks, run `./scripts/test/install/docker.sh enter`; type `exit` to leave. To clean up, run `./scripts/test/install/docker.sh cleanup`.

Troubleshooting: check the Docker service if the container will not start; use `cleanup` then `setup` to recreate it. If installation fails, enter the container, inspect `docker logs dotfiles-test`, or use `reset` before retrying.

### Standalone installer image

The separate Ubuntu 22.04 image is defined in `scripts/test/install/Dockerfile`; it runs installation phases and verification during the build. Keep the repository root as its build context:

```bash
docker build -f scripts/test/install/Dockerfile -t dotfiles-install-test .
```

This is separate from the Ubuntu 24.04 container harness above. Building it downloads packages and runs installer checks inside the image; it is not a lightweight syntax check.

## Support utility

`scripts/test/support/home-env.sh` logs `$HOME` and tilde expansion to `~/dotfiles/scripts/logs/test.log`. It is a probe, not a focused test; running it writes into the current user's home directory.
