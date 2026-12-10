#!/usr/bin/env zsh

emulate -LR zsh
setopt errexit nounset pipefail

script_dir="${0:A:h}"
repo_root="${script_dir}/../../.."
cd "$repo_root"

config_file="$repo_root/tmux/.config/tmux/tmux.conf"
baseline_file="$script_dir/native-bindings.tsv"

fail() {
    print -u2 -- "FAIL: $*"
    exit 1
}

assert_eq() {
    local expected="$1" actual="$2" label="$3"
    [[ "$actual" == "$expected" ]] || fail "$label: expected '$expected', got '$actual'"
}

assert_contains() {
    local value="$1" expected="$2" label="$3"
    [[ "$value" == *"$expected"* ]] || fail "$label: missing '$expected'"
}

assert_color() {
    local style="${1:l}" color="${2:l}" label="$3"
    assert_contains "$style" "$color" "$label"
}

[[ -f "$config_file" ]] || fail "native entrypoint not found: tmux/.config/tmux/tmux.conf"
[[ -f "$baseline_file" ]] || fail "baseline not found: $baseline_file"

for native_file in \
    "$config_file" \
    "$repo_root/tmux/.config/tmux/tmux.conf.local" \
    "$repo_root/tmux/.config/tmux/themes/cobalt2.conf"; do
    if grep -Eq 'tmux_conf_[[:alnum:]_]+=|^set\(\)|^setw\(\)|is_vim=' "$native_file"; then
        fail "OMT shell syntax remains in $native_file"
    fi
done

tmp_dir="$(mktemp -d)"
socket="nc-$$"
test_home="$tmp_dir/home"
mkdir -p "$test_home/.config/tmux/plugins/tpm" "$test_home/.config/tmux/themes"
ln -s "$config_file" "$test_home/.config/tmux/tmux.conf"
ln -s "$repo_root/tmux/.config/tmux/tmux.conf.local" "$test_home/.config/tmux/tmux.conf.local"
ln -s "$repo_root/tmux/.config/tmux/themes/cobalt2.conf" \
    "$test_home/.config/tmux/themes/cobalt2.conf"

# Exercise the startup hook in isolation from the user's mutable plugin checkout.
cat > "$test_home/.config/tmux/plugins/tpm/tpm" <<'EOF'
#!/bin/sh
tmux bind-key I display-message install_plugins
tmux bind-key "$(tmux show-option -gqv @tpm-update)" display-message update_plugins
tmux bind-key M-u display-message clean_plugins
EOF
chmod +x "$test_home/.config/tmux/plugins/tpm/tpm"

tmux_private() {
    TMUX_TMPDIR="$tmp_dir" tmux -L "$socket" "$@"
}

assert_prefix_binding() {
    local key="$1" expected="$2" actual
    actual="$(tmux_private list-keys -T prefix "$key")" \
        || fail "could not inspect prefix binding $key"
    assert_contains "$actual" "$expected" "prefix binding $key"
}

cleanup() {
    tmux_private kill-server >/dev/null 2>&1 || true
    rm -rf -- "$tmp_dir"
}

trap cleanup EXIT INT TERM

export HOME="$test_home"
unset TMUX TMUX_PANE

tmux_private -f /dev/null new-session -d -s native-config-test
tmux_private list-keys -a > "$tmp_dir/default.keys"
tmux_private source-file "$test_home/.config/tmux/tmux.conf" \
    || fail "tmux could not source tmux/.config/tmux/tmux.conf"
tmux_private list-keys -a > "$tmp_dir/configured.keys"

# Compare changed and removed bindings against the same tmux binary's defaults.
# Collapse display padding before comparing commands across key table widths.
python3 - "$tmp_dir/default.keys" "$tmp_dir/configured.keys" > "$tmp_dir/actual.ids" <<'PYTHON'
import re
import sys
from pathlib import Path

def bindings(filename):
    result = {}
    for line in Path(filename).read_text().splitlines():
        match = re.match(r"bind-key(.*?)\s+-T\s+(\S+)\s+(\S+)\s+(.*)", line)
        if match:
            flags, table, key, command = match.groups()
            result[table, key] = (flags.strip(), command)
    return result

default, configured = map(bindings, sys.argv[1:])
for (table, key) in sorted(default.keys() | configured.keys()):
    if default.get((table, key)) != configured.get((table, key)):
        change = "-" if (table, key) not in configured else "+"
        print(change, table, key, sep="\t")
PYTHON

diff -u "$baseline_file" "$tmp_dir/actual.ids" || fail "repository binding changes differ from baseline"

assert_eq C-a "$(tmux_private show-option -gqv prefix)" "prefix"
assert_eq C-a "$(tmux_private show-option -gqv prefix2)" "secondary prefix"
assert_eq 10000 "$(tmux_private show-option -gqv history-limit)" "history limit"
assert_eq 1000 "$(tmux_private show-option -gqv display-time)" "message display time"
assert_eq 600 "$(tmux_private show-option -gqv repeat-time)" "repeat binding time"
assert_eq on "$(tmux_private show-option -gqv mouse)" "mouse option"
assert_eq 'exec /bin/zsh' "$(tmux_private show-option -gqv default-command)" "default command"
assert_eq top "$(tmux_private show-option -gqv status-position)" "status position"
assert_eq 1 "$(tmux_private show-option -gqv base-index)" "base index"
assert_eq on "$(tmux_private show-option -gqv status)" "status enabled"
assert_eq 10 "$(tmux_private show-option -gqv status-interval)" "status interval"
assert_eq left "$(tmux_private show-option -gqv status-justify)" "status justification"
assert_eq 1000 "$(tmux_private show-option -gqv status-left-length)" "status left length"
assert_eq 1000 "$(tmux_private show-option -gqv status-right-length)" "status right length"
assert_eq on "$(tmux_private show-option -gqv set-titles)" "terminal titles"
assert_eq '#h ❐ #S ● #I #W' "$(tmux_private show-option -gqv set-titles-string)" "terminal title format"
assert_eq on "$(tmux_private show-option -gqv focus-events)" "focus events"
assert_eq on "$(tmux_private show-option -gqv extended-keys)" "extended keys"
assert_eq csi-u "$(tmux_private show-option -gqv extended-keys-format)" "extended key format"
assert_eq on "$(tmux_private show-option -gqv set-clipboard)" "clipboard integration"
assert_eq tmux-256color "$(tmux_private show-option -gqv default-terminal)" "terminal type"
assert_contains "$(tmux_private show-option -gqv terminal-features)" 'xterm*:RGB' "RGB terminal feature"
assert_eq on "$(tmux_private show-option -gqv renumber-windows)" "renumber windows"
assert_eq off "$(tmux_private show-option -gqv detach-on-destroy)" "detach on destroy"
assert_eq 1 "$(tmux_private show-window-option -gv pane-base-index)" "pane base index"
assert_eq vi "$(tmux_private show-window-option -gv mode-keys)" "copy-mode keys"
assert_eq on "$(tmux_private show-window-option -gv monitor-activity)" "activity monitoring"
assert_eq 800 "$(tmux_private show-window-option -gv display-panes-time)" "pane display time"

assert_prefix_binding l 'select-pane -R'
assert_prefix_binding L 'resize-pane -R 2'
assert_prefix_binding m 'if-shell -F'
assert_prefix_binding m 'set -g mouse off'
assert_prefix_binding m 'set -g mouse on'
assert_prefix_binding r 'source-file'
assert_prefix_binding R 'source-file'
ai_chat_rename_binding="$(tmux_private list-keys -T ai-tools n)" \
    || fail "could not inspect AI chat rename binding"
assert_contains "$ai_chat_rename_binding" 'rename-chat.sh' "AI chat rename binding"
assert_contains "$(<"$repo_root/tmux/.config/tmux/scripts/popup/help/tables/ai-tools.txt")" \
    'n	Name the current agent chat window' "AI chat rename help row"
copy_mode_escape="$(tmux_private list-keys -T copy-mode-vi Escape)"
assert_contains "$copy_mode_escape" 'send-keys -X cancel' "vi copy-mode Escape exits copy mode"

plugin_config="$(<"$repo_root/tmux/.config/tmux/tmux.conf.local")"
for plugin in \
    tmux-plugins/tmux-sensible \
    nhdaly/tmux-better-mouse-mode \
    tmux-plugins/tmux-yank \
    Morantron/tmux-fingers \
    jtmcginty/tmux-session-dots \
    cesarferreira/tmux.expose \
    joryeugene/tmux-jumplist \
    hamolicious/back-in-5 \
    laktak/tome \
    Subbeh/tmux-tpad; do
    assert_contains "$plugin_config" "@plugin '$plugin'" "declared TPM plugin $plugin"
done

prefix_bindings="$(tmux_private list-keys -T prefix)"
assert_contains "$prefix_bindings" 'install_plugins' "TPM install binding"
assert_contains "$prefix_bindings" 'update_plugins' "TPM update binding"

status_left="$(tmux_private show-option -gqv status-left)"
status_right="$(tmux_private show-option -gqv status-right)"
message_command_style="$(tmux_private show-option -gqv message-command-style)"
message_style="$(tmux_private show-option -gqv message-style)"
message_format="$(tmux_private show-option -gqv message-format)"
copy_selection_style="$(tmux_private display-message -p '#{E:copy-mode-selection-style}')"
copy_selection_option="$(tmux_private show-option -gqv copy-mode-selection-style)"
mode_style="$(tmux_private display-message -p '#{E:mode-style}')"
assert_color "$message_style" 'fill=#ffc600' "display-message full-row background"
assert_color "$message_command_style" 'fill=#1c1c1c' "command prompt full-row background"
assert_color "$(tmux_private display-message -p '#{E:message-style}')" 'fill=#ffc600' "expanded prompt background"
assert_color "$(tmux_private display-message -p '#{E:message-command-style}')" 'fg=#ffc600' "expanded command prompt foreground"
assert_contains "$message_format" '#[width=100%]' "full-width prompt and message area"
assert_contains "$message_format" '#[fill=#1C1C1C]' "command-mode background fill"
assert_contains "$message_format" '#[fill=#ffc600]' "display-message background fill"
assert_color "$copy_selection_option" 'bg=#ffc600' "explicit copy-mode selection background"
assert_eq "$mode_style" "$copy_selection_style" "copy-mode selection matches mode highlight"
status_formats="$status_left $status_right"
assert_eq '#[fg=#080808,bg=#ffc600,bold] ❐ #s #[default]' "${status_left:l}" "session name left status"
[[ "$status_right" != *'#h | ↑'* ]] || fail "status-right still uses the replaced hostname-first layout"
[[ "$status_right" != *'%R'* ]] || fail "status-right still shows the time"
[[ "$status_right" != *'%d %b'* ]] || fail "status-right still shows the date"
for omt_format in session_dots uptime_y uptime_dy uptime_d uptime_h uptime_m username root; do
    [[ "$status_formats" != *"#{${omt_format}}"* ]] \
        || fail "status still depends on OMT format #{${omt_format}}"
done
assert_contains "$status_right" "#[fg=#ffc600,bg=#0d3a58] #(~/.config/tmux/plugins/tmux-session-dots/scripts/session-dots.sh" "spaced yellow native session dots segment"
assert_contains "$status_right" '#[fg=#ffc600,bg=#0050a4,bold]' "legacy uptime segment colors"
assert_contains "$status_right" "s/ days?/d/g" "compact uptime days"
assert_contains "$status_right" "s/ hours?/h/g" "compact uptime hours"
assert_contains "$status_right" "s/ minutes?/m/g" "compact uptime minutes"
assert_contains "$status_right" '#[fg=#080808,bg=#ffc600,bold]' "legacy username segment colors"
assert_contains "$status_right" '↑ #(uptime ' "spaced uptime icon"
[[ "$status_formats" != *'${HOME}/.tmux.conf'* ]] \
    || fail "status still sources helpers from ~/.tmux.conf"

inactive_style="$(tmux_private show-window-option -gv window-status-style)"
last_style="$(tmux_private show-window-option -gv window-status-last-style)"
inactive_format="$(tmux_private show-window-option -gv window-status-format)"
current_format="$(tmux_private show-window-option -gv window-status-current-format)"
current_style="$(tmux_private show-window-option -gv window-status-current-style)"
assert_color "$inactive_style" 'fg=#ffffff' "inactive window foreground"
assert_color "$inactive_style" 'bg=#193549' "inactive window background"
assert_color "$last_style" 'fg=#ffc600' "last-active window foreground"
assert_color "$last_style" 'bg=#193549' "last-active window background"
assert_color "$current_style" 'fg=#1c1c1c' "active window foreground"
assert_color "$current_style" 'bg=#00aaff' "active window background"
assert_contains "${inactive_format:l}" '#[fg=#e4e4e4,bg=#0d3a58] #i:#w' "inactive window labels"
assert_contains "${current_format:l}" '#[fg=#1c1c1c,bg=#00aaff,bold] #i #[fg=#ffc600,bg=#0050a4,bold] #w' "active window labels"
[[ "${inactive_format:l}" != *'#[fg=#ffffff'* ]] \
    || fail "inactive format hard-codes white over last-window style"
print -- "PASS: isolated native tmux config matches $(wc -l < "$baseline_file" | tr -d ' ') binding changes and required options, plugins, formats, and colors"
