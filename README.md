# dotfiles

## Quick Start

To set up your environment, clone this repository and run the main installer. It will guide you through the process and automatically configure all necessary tools and security hooks.

```bash
git clone https://github.com/lalitmee/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

All of my dotfiles are here. 👍

## Repository layout

- App directories such as `nvim/`, `tmux/`, and `zsh/` are deployable GNU Stow packages.
- [Implementation plans](docs/superpowers/plans/) and [designs, specifications, and companion references](docs/superpowers/specs/) share one canonical location under `docs/superpowers/`.
- [Research notes](docs/research/) and [exported sessions](docs/sessions/) belong under `docs/`, not in the root or deployable packages. Keep session artifacts alongside their transcript in an `artifacts/` directory.
- [Installer](scripts/install/README.md), [backup](scripts/backup/), and [test helpers](scripts/test/README.md) live under `scripts/`.
- Stow helpers are `./scripts/stow/link_packages.sh` (link selected packages, unlinking existing links first) and `./scripts/stow/unlink_packages.sh` (unlink selected packages). They use `DOTFILES` and comma-separated `STOW_FOLDERS`; the link helper defaults to `~/dotfiles` and its built-in package list, while the unlink helper requires both variables to be set. Both commands change home-directory symlinks; run them only when intended.

Keep the root for repository-wide documentation, shared tool configuration, and the `install.sh` bootstrap entry point.

## Linting and formatting

The Git hooks automatically format and lint staged files. If a formatter makes
changes, review and stage those changes, then retry the commit. For partially
staged files, use `git add -p` to keep unrelated edits out of the commit.
First-time setup needs network access for pinned tool packages. Python 3, tmux,
and Zsh must be available on the host.

```sh
pre-commit install
pre-commit run
pre-commit run --files path/to/file
pre-commit run --all-files
```

| Files                                                       | Checks and formatters                                                                                       |
| ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| POSIX shell and Bash, including scripts detected by shebang | ShellCheck warnings and errors, plus shfmt                                                                  |
| Zsh scripts and startup files                               | Zsh syntax and four-space EditorConfig indentation                                                          |
| Python                                                      | Ruff lint and format                                                                                        |
| Lua                                                         | StyLua parsing and formatting with `stylua.toml`                                                            |
| TOML                                                        | Taplo lint and format with `taplo.toml`                                                                     |
| JavaScript, TypeScript, JSX, TSX                            | Oxlint and Prettier                                                                                         |
| CSS, HTML, JSON, JSONC, YAML, Markdown                      | Prettier using `prettier/.prettierrc.json`, plus strict JSON and YAML validation where applicable           |
| XML, SVG, TextMate themes                                   | XML well-formedness                                                                                         |
| Tmux                                                        | Duplicate bindings and popup help coverage                                                                  |
| Other text and app-specific formats                         | Line-ending and conflict-marker checks, EditorConfig, and available [runtime tests](scripts/test/README.md) |

Use the corresponding formatter in your editor to apply fixes. App-specific formats such as i3 config,
Rasi, KDL, and Emacs Lisp use their native tooling for syntax and formatting.
The encrypted bookmarks file uses the vault check.

## Configurations

This dotfiles repository includes configuration for:

- **Zed Editor** - Editor settings, keybindings, and theme configuration
  - See `zed/README.md` for details
  - Security-first design: no secrets tracked in version control
  - Ready for future environment variable interpolation support
  - Install with: `stow zed`

And more...

## Reusable agent skills

See [skills](skills/README.md) for project-neutral skills, including Excalidraw diagram design and arrow-binding checks for Codex and Cursor.

## Screenshots

### neovim

![neovim](https://user-images.githubusercontent.com/10762218/216720123-b7b7456f-f245-477d-a287-b580c55d2534.png)

### tmux

![tmux](https://user-images.githubusercontent.com/10762218/216720167-176b70d3-1b99-4a33-aac5-44954f6377b4.png)

To remove Ubuntu's duplicate tmux after the `/usr/local` source build is verified, run `install-tmux --cleanup-distro`. It previews the apt removal and requires confirmation. Then verify the active binary and package state:

```bash
whence -a tmux
tmux -V
dpkg-query -W tmux # expected to report that the package is not installed
```

The weekly update check is opt-in. From the dotfiles repository, link its user units and enable the timer:

```bash
stow systemd
systemctl --user daemon-reload
systemctl --user enable --now tmux-update-check.timer
systemctl --user status tmux-update-check.timer
journalctl --user -u tmux-update-check.service
```

It only checks for updates and sends a desktop notification when one is available; it never installs updates. Disable it with `systemctl --user disable --now tmux-update-check.timer`.
