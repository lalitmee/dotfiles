#!/usr/bin/env zsh

set -euo pipefail

script_dir="${0:A:h}"
repo_root="${script_dir:h:h:h:h}"
palette_script="$repo_root/bin/.config/bin/workmux-agent-palette"

if [[ ! -x "$palette_script" ]]; then
    print -u2 "FAIL: $palette_script is missing or not executable"
    exit 1
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

source "$palette_script"

# 1. Verify environment setup works cleanly
setup_environment
tmux_bin="$(command -v tmux 2>/dev/null || true)"

# 2. Test agent scan with simulated commands in PATH
mock_bin="$tmp_dir/bin"
mkdir -p "$mock_bin"
touch "$mock_bin/opencode" "$mock_bin/pi" "$mock_bin/cursor" "$mock_bin/agy" "$mock_bin/copilot"
chmod +x "$mock_bin"/*

PATH="$mock_bin:/bin:/usr/bin"
scan_agents

# Static list has 11 entries (grok removed)
if (( ${#ITEM_IDS[@]} != 11 )); then
    print -u2 "FAIL: expected 11 agents in static catalog, found ${#ITEM_IDS[@]}"
    exit 1
fi

# Verify static keys & labels
if [[ "${ITEM_IDS[1]}" != "opencode" || "${ITEM_KEYS[1]}" != "1" || "${ITEM_MNEMONICS[1]}" != "o" || "${ITEM_INSTALLED[1]}" != "1" ]]; then
    print -u2 "FAIL: opencode metadata mismatch"
    exit 1
fi

if [[ "${ITEM_IDS[2]}" != "pi" || "${ITEM_KEYS[2]}" != "2" || "${ITEM_MNEMONICS[2]}" != "p" || "${ITEM_INSTALLED[2]}" != "1" ]]; then
    print -u2 "FAIL: pi metadata mismatch"
    exit 1
fi

if [[ "${ITEM_IDS[3]}" != "agy" || "${ITEM_KEYS[3]}" != "3" || "${ITEM_MNEMONICS[3]}" != "a" || "${ITEM_INSTALLED[3]}" != "1" || "${ITEM_CMDS[3]}" != "agy --dangerously-skip-permissions" ]]; then
    print -u2 "FAIL: agy metadata or command mismatch"
    exit 1
fi

# Uninstalled entry (e.g. vibe or omp)
if [[ "${ITEM_IDS[10]}" != "vibe" || "${ITEM_KEYS[10]}" != "0" || "${ITEM_INSTALLED[10]}" != "0" ]]; then
    print -u2 "FAIL: vibe should be marked uninstalled"
    exit 1
fi

# 3. Test key resolution
idx=$(resolve_key_to_agent_index "1")
if [[ "$idx" != "1" ]]; then
    print -u2 "FAIL: key '1' did not resolve to 1, got $idx"
    exit 1
fi

idx=$(resolve_key_to_agent_index "o")
if [[ "$idx" != "1" ]]; then
    print -u2 "FAIL: mnemonic 'o' did not resolve to 1, got $idx"
    exit 1
fi

idx=$(resolve_key_to_agent_index "v")
if [[ "$idx" != "10" ]]; then
    print -u2 "FAIL: mnemonic 'v' did not resolve to 10, got $idx"
    exit 1
fi

# 4. Test row formatting output
rows=$(format_plain_filter_rows)
if ! print -r -- "$rows" | grep -q "\[1 / o\]  opencode"; then
    print -u2 "FAIL: filter output missing opencode formatting"
    exit 1
fi

if ! print -r -- "$rows" | grep -q "\[0 / v\]  vibe"; then
    print -u2 "FAIL: filter output missing vibe formatting"
    exit 1
fi

# 5. Verify grok is not in catalog
for id in "${ITEM_IDS[@]}"; do
    if [[ "$id" == "grok" ]]; then
        print -u2 "FAIL: grok should have been removed from the static catalog"
        exit 1
    fi
done

# 6. Session history formatting
record_agent_history "opencode" "opencode" "#00AAFF" 0 134 "1/o"
record_agent_history "cursor" "cursor" "#FF9A00" 130 5 "5/u"

history_rows=$(format_plain_history_rows)
if ! print -r -- "$history_rows" | grep -q "^ 1  5/u"; then
    print -u2 "FAIL: history missing launch key for newest row"
    exit 1
fi

if ! print -r -- "$history_rows" | grep -q "^ 1  .*  cursor"; then
    print -u2 "FAIL: history missing newest cursor row"
    exit 1
fi

if ! print -r -- "$history_rows" | grep -q "^ 2  .*  opencode"; then
    print -u2 "FAIL: history missing second opencode row"
    exit 1
fi

if ! print -r -- "$history_rows" | grep -q "#   Key"; then
    print -u2 "FAIL: history missing Key column header"
    exit 1
fi

launch_key=$(format_history_launch_key 8 key)
if [[ "$launch_key" != "8/k" ]]; then
    print -u2 "FAIL: expected copilot launch key 8/k, got $launch_key"
    exit 1
fi

if [[ "${ITEM_IDS[8]}" != "copilot" || "${ITEM_CMDS[8]}" != "copilot --banner" ]]; then
    print -u2 "FAIL: copilot metadata or command mismatch"
    exit 1
fi

end_time=$(format_history_end_time 1700000000)
if [[ ! "$end_time" =~ ^[0-9]{2}:[0-9]{2}$ ]]; then
    print -u2 "FAIL: expected HH:MM timestamp from format_history_end_time, got '$end_time'"
    exit 1
fi

grep -Fx $'C-i / l\tWorkmux agent launcher palette (new window)' \
    "$repo_root/tmux/.config/tmux/scripts/popup/help/tables/ai-tools.txt" >/dev/null \
    || { print -u2 "FAIL: ai-tools help table missing palette shortcut"; exit 1; }

if [[ -n "$tmux_bin" ]]; then
    awk '/^bind-key -T ai-tools (C-i|l) /' "$repo_root/tmux/.config/tmux/tmux.conf.local" > "$tmp_dir/ai-tools.conf"
    socket="agent-palette-$$"
    TMUX_TMPDIR="$tmp_dir" "$tmux_bin" -L "$socket" -f /dev/null new-session -d -s test
    TMUX_TMPDIR="$tmp_dir" "$tmux_bin" -L "$socket" source-file "$tmp_dir/ai-tools.conf"
    binding_ci=$(TMUX_TMPDIR="$tmp_dir" "$tmux_bin" -L "$socket" list-keys -T ai-tools C-i)
    binding_l=$(TMUX_TMPDIR="$tmp_dir" "$tmux_bin" -L "$socket" list-keys -T ai-tools l)
    TMUX_TMPDIR="$tmp_dir" "$tmux_bin" -L "$socket" kill-server >/dev/null 2>&1 || true
    [[ "$binding_ci" == *new-window* && "$binding_ci" == *workmux-agent-palette* ]] \
        || { print -u2 "FAIL: ai-tools C-i binding mismatch: $binding_ci"; exit 1; }
    [[ "$binding_l" == *new-window* && "$binding_l" == *workmux-agent-palette* ]] \
        || { print -u2 "FAIL: ai-tools l binding mismatch: $binding_l"; exit 1; }
fi

print "workmux agent palette tests passed successfully"
