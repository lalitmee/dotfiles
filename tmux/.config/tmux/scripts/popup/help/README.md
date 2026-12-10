# Tmux Help System

A modular help system for tmux that displays keybindings in beautiful gum tables.

## Features

- **Modular Design**: Each help table is in its own file
- **Beautiful UI**: Uses gum tables with tmux theme colors
- **Easy Maintenance**: Simple text files for help content
- **Popup Interface**: Non-blocking help display

## Usage

### From Command Line

```bash
# Show help for a specific table
./help.sh ai-tools
./help.sh second-brain
./help.sh layout-mode
./help.sh global

# List all available tables
./help.sh --list

# Show usage
./help.sh --help
```

### From Tmux

- `C-a C-i ?` → AI tools help
- `C-a C-b ?` → Second brain help
- `C-b ?` → Layout mode help
- `C-a /` → Global help

## File Structure

```
help/
├── help.sh              # Main help script
├── README.md           # This file
├── tables/
│   ├── ai-tools.txt    # AI tools keybindings
│   ├── second-brain.txt # Second brain keybindings
│   ├── layout-mode.txt # Layout mode keybindings
│   └── global.txt      # Global keybindings
└── templates/          # Future templates
```

## Adding New Help Tables

1. Create a new `.txt` file in the `tables/` directory
2. Format: Tab-separated values with header row
3. Update tmux config to bind `?` in that table
4. Add documentation to this README

### Example Table Format

```
Key	Description
g	Gemini AI assistant
o	OpenCode AI assistant
q	Quit table
```

## Dependencies

- **gum**: For beautiful table display
  - macOS: `brew install gum`
  - Linux: Check your package manager

## Maintenance Notes

Use one key per row in each mode's help table. Add or remove the help row
when a binding changes. The global table is a curated list of shortcuts.
Descriptions are written by hand.

Pre-commit runs `python3 scripts/test/tmux/keybinding-help.py` from the
repository root. It checks for conflicting repository-owned bindings in the
same key table, missing and stale mode entries, and stale global shortcuts.
The check parses the repository config on a private socket. Installed plugins
and machine-local themes are outside its binding scan.

## Customization

Colors are defined in `help.sh` and match the tmux cobalt2 theme:

- Header: Yellow text on dark blue background
- Body: White text on dark background
- Border: Blue rounded border

Modify the color variables in `help.sh` to match your theme.
