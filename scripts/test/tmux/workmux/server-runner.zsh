#!/usr/bin/env zsh

set -euo pipefail

script_dir="${0:A:h}"
repo_root="${script_dir:h:h:h:h}"
runner="$repo_root/tmux/.config/tmux/scripts/popup/runner/server-runner.sh"
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

source "$runner"

mkdir -p "$tmp_dir/node" "$tmp_dir/python" "$tmp_dir/empty"
cat > "$tmp_dir/node/package.json" <<'EOF'
{
  "scripts": {
    "build": "vite build",
    "dev": "vite --host",
    "serve:local": "vite preview",
    "test": "vitest",
    "start": "node server.js"
  }
}
EOF
cat > "$tmp_dir/python/pyproject.toml" <<'EOF'
[project]
name = "sample"
EOF

scripts=("${(@f)$(discover_server_scripts "$tmp_dir/node/package.json")}")
[[ "${(j:,:)scripts}" == "dev,serve:local,start" ]]
server_scripts=("${scripts[@]}")
[[ "$(server_action_key 1)" == "1" ]]
[[ "$(server_action_key 10)" == "0" ]]
[[ "$(server_action_key 11)" == "a" ]]
[[ "$(resolve_server_key 2)" == "2" ]]
[[ "$(server_mnemonic_for_index 1)" == d ]]
[[ "$(server_mnemonic_for_index 2)" == v ]]
[[ "$(server_mnemonic_for_index 3)" == s ]]
[[ "$(resolve_server_key D)" == 1 ]]
[[ "$(resolve_server_key v)" == 2 ]]
server_scripts=(dev dev:local start)
[[ "$(server_mnemonic_for_index 1)" == d ]]
if server_mnemonic_for_index 2 >/dev/null; then
    print -u2 'FAIL: namespaced variant stole the canonical mnemonic'
    exit 1
fi
server_scripts=(dev:local dev:prod)
if server_mnemonic_for_index 1 >/dev/null || server_mnemonic_for_index 2 >/dev/null; then
    print -u2 'FAIL: ambiguous variants received a mnemonic'
    exit 1
fi
server_scripts=(dev:local)
[[ "$(server_mnemonic_for_index 1)" == d ]]
server_scripts=(dev)
for (( i = 2; i <= 14; i++ )); do server_scripts+=("dev:variant$i"); done
[[ "$(server_action_key 14)" == d && "$(resolve_server_key d)" == 14 ]]
if server_mnemonic_for_index 1 >/dev/null; then
    print -u2 'FAIL: mnemonic collided with a positional key'
    exit 1
fi
server_scripts=("${scripts[@]}")
if resolve_server_key z >/dev/null; then
    print -u2 "FAIL: unknown server key resolved"
    exit 1
fi
[[ "$(server_action_key 17)" != "q" ]]
[[ "$(detect_project_type "$tmp_dir/node")" == "Node.js project" ]]
[[ "$(detect_project_type "$tmp_dir/python")" == "Python project" ]]
[[ "$(detect_project_type "$tmp_dir/empty")" == "Unknown project type" ]]

# Rendering must preserve ANSI colors through both gum style calls and center the card.
server_terminal_geometry() { print -r -- '100 35'; }
clear() { :; }
cd -- "$tmp_dir/node"
rendered="$(render_server_menu 'Node.js project' npm)"
[[ "$rendered" == *$'\e[38;2;0;170;255m'* ]] || { print -u2 'FAIL: cyan border/rows missing'; exit 1; }
[[ "$rendered" == *$'\e[38;2;255;198;0m'* ]] || { print -u2 'FAIL: yellow heading missing'; exit 1; }
[[ "$rendered" == *'Workmux Server Launcher'* && "$rendered" == *'Enter'*'Default'* ]] || {
    print -u2 'FAIL: server card content missing'
    exit 1
}
[[ "$rendered" != *'\\e['* && "$rendered" != *'Press a command key'* ]] || {
    print -u2 'FAIL: raw escapes or external prompt in card'
    exit 1
}
plain_rendered="$(print -r -- "$rendered" | sed -E 's/\x1b\[[0-9;]*m//g')"
print -r -- "$plain_rendered" | awk '
    /npm run dev/ { dev = index($0, "npm run dev"); first_hint = index($0, "press 1 or d") }
    /npm run start/ { start = index($0, "npm run start"); last_hint = index($0, "press 3 or s") }
    END { exit !(dev > 0 && dev == start && first_hint > 0 && first_hint == last_hint) }
' || { print -u2 'FAIL: server command or hint columns are not aligned'; exit 1; }

server_terminal_geometry() { print -r -- '64 35'; }
server_scripts=('dev' 'serve:local-with-a-very-long-script-name')
narrow="$(render_server_menu 'Node.js project' npm | sed -E 's/\x1b\[[0-9;]*m//g')"
[[ "$narrow" == *'serve:local…'* && "$narrow" == *'[1 / d]'* && "$narrow" == *'[2 / v]'* && "$narrow" != *'press 1'* ]] || {
    print -u2 'FAIL: narrow server rows are not compact or truncated'
    exit 1
}

# The post-exit hint uses a colored rounded box without clearing server logs.
for exit_label in ok 'exit 130'; do
    exited="$(render_server_exit dev "$exit_label" '12s')"
    [[ "$exited" == *'╭'* && "$exited" == *'╯'* && "$exited" == *$'\e[38;2;0;170;255m'* && "$exited" == *$'\e[38;2;255;198;0m'* ]] || {
        print -u2 'FAIL: exit hint border or key colors missing'
        exit 1
    }
    exit_plain="$(print -r -- "$exited" | sed -E 's/\x1b\[[0-9;]*m//g')"
    [[ "$exit_plain" == *"Server dev exited ($exit_label, 12s)."* && "$exit_plain" == *'[r] Restart'*'[q] Shell'*'[any key] Palette'* && "$exited" != *'\\e['* ]] || {
        print -u2 'FAIL: exit hint content missing or raw escapes leaked'
        exit 1
    }
done

# Bun lockfile detection
mkdir -p "$tmp_dir/bun" "$tmp_dir/mock-bin" "$tmp_dir/make"
touch "$tmp_dir/bun/bun.lock" "$tmp_dir/mock-bin/bun"
chmod +x "$tmp_dir/mock-bin/bun"
[[ "$(PATH="$tmp_dir/mock-bin:$PATH" server_package_manager "$tmp_dir/bun")" == "bun" ]] || {
    print -u2 'FAIL: bun.lock did not select bun package manager'
    exit 1
}

# Makefile target discovery and make command rendering
cat > "$tmp_dir/make/Makefile" <<'EOF'
.PHONY: dev build
PORT := 3000

dev:
	vite

run:
	python -m http.server

build:
	echo build
EOF
make_scripts=("${(@f)$(discover_makefile_scripts "$tmp_dir/make/Makefile")}")
[[ "${(j:,:)make_scripts}" == "dev,run" ]] || {
    print -u2 "FAIL: unexpected Makefile server targets: ${(j:,:)make_scripts}"
    exit 1
}
server_terminal_geometry() { print -r -- '100 35'; }
server_scripts=("${make_scripts[@]}")
cd -- "$tmp_dir/make"
make_rendered="$(render_server_menu 'Make-based project' make | sed -E 's/\x1b\[[0-9;]*m//g')"
[[ "$make_rendered" == *'make dev'* && "$make_rendered" != *'make run dev'* ]] || {
    print -u2 'FAIL: make command label should render as "make dev"'
    exit 1
}

# Last-run summary line
SERVER_LAST_SCRIPT="dev"
SERVER_LAST_EXIT="130"
SERVER_LAST_DURATION="12s"
SERVER_LAST_ENDED="14:05"
last_rendered="$(render_server_menu 'Make-based project' make)"
[[ "$last_rendered" != *'\\e['* ]] || {
    print -u2 'FAIL: raw escape leaked in last-run summary'
    exit 1
}
last_plain="$(print -r -- "$last_rendered" | sed -E 's/\x1b\[[0-9;]*m//g')"
[[ "$last_plain" == *'Last: dev'* && "$last_plain" == *'exit 130'* && "$last_plain" == *'12s'* ]] || {
    print -u2 'FAIL: last-run summary missing from rendered card'
    exit 1
}

grep -Fx $'S\tWorkmux server palette (new window)' \
    "$repo_root/tmux/.config/tmux/scripts/popup/help/tables/dev-mode.txt" >/dev/null \
    || { print -u2 'FAIL: dev-mode help table missing server palette shortcut'; exit 1; }

if command -v tmux >/dev/null 2>&1; then
    awk '/^bind-key -T dev-mode S /' "$repo_root/tmux/.config/tmux/tmux.conf.local" > "$tmp_dir/dev-mode.conf"
    socket="server-palette-$$"
    TMUX_TMPDIR="$tmp_dir" tmux -L "$socket" -f /dev/null new-session -d -s test
    TMUX_TMPDIR="$tmp_dir" tmux -L "$socket" source-file "$tmp_dir/dev-mode.conf"
    binding_s=$(TMUX_TMPDIR="$tmp_dir" tmux -L "$socket" list-keys -T dev-mode S)
    TMUX_TMPDIR="$tmp_dir" tmux -L "$socket" kill-server >/dev/null 2>&1 || true
    [[ "$binding_s" == *new-window* && "$binding_s" == *workmux-server-palette* ]] \
        || { print -u2 "FAIL: dev-mode S binding mismatch: $binding_s"; exit 1; }
fi

print "server runner tests passed"
