#!/usr/bin/env zsh

set -euo pipefail

ROOT=${0:A:h:h:h:h:h}
UPDATER="$ROOT/tmux/.config/tmux/scripts/popup/ai/update.sh"
UTILS="$ROOT/scripts/install/utils.zsh"

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/ai-update-dispatch.XXXXXX")
trap 'rm -rf "$TMP_ROOT"' EXIT

fail() {
    print -u2 "FAIL: $*"
    exit 1
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local label="$3"
    [[ "$haystack" == *"$needle"* ]] || fail "$label (expected to find: $needle)"
}

assert_not_contains() {
    local haystack="$1"
    local needle="$2"
    local label="$3"
    [[ "$haystack" != *"$needle"* ]] || fail "$label (did not expect to find: $needle)"
}

# Build a clean system bin directory without host mise/opencode/claude/codex/agy/pi.
SYS_BIN="$TMP_ROOT/sys-bin"
mkdir -p "$SYS_BIN"
for cmd in awk cat curl echo grep mktemp rm sed sh sleep tr zsh; do
    cmd_path=$(whence -p "$cmd") || fail "missing host command: $cmd"
    ln -sf "$cmd_path" "$SYS_BIN/$cmd"
done

create_mock_gum() {
    local dir="$1"
    cat > "$dir/gum" <<'EOF'
#!/bin/sh
sub="$1"
shift
case "$sub" in
    table)
        cat
        ;;
    style)
        last=""
        for arg in "$@"; do
            case "$arg" in
                --*) ;;
                *) last="$arg" ;;
            esac
        done
        if [ -n "$last" ]; then
            printf '%s\n' "$last"
        else
            cat
        fi
        ;;
    *)
        exit 0
        ;;
esac
EOF
    chmod +x "$dir/gum"
    cat > "$dir/gum_style" <<'EOF'
#!/bin/sh
printf '%s\n' "$*"
EOF
    chmod +x "$dir/gum_style"
}

create_mock_npm() {
    local dir="$1"
    local log_file="$2"
    cat > "$dir/npm" <<EOF
#!/bin/sh
printf 'npm %s\n' "\$*" >> "$log_file"
if [ "\$1" = "list" ]; then
    pkg="\$4"
    case "\$pkg" in
        @anthropic-ai/claude-code) printf '%s@2.1.333\n' "\$pkg" ;;
        @openai/codex) printf '%s@0.172.0\n' "\$pkg" ;;
    esac
    exit 0
fi
exit 0
EOF
    chmod +x "$dir/npm"
}

create_mock_cli_tools() {
    local dir="$1"
    local log_file="$2"
    local state_dir="$3"
    local fail_opencode="${4:-0}"

    mkdir -p "$dir" "$state_dir"
    printf 'v2.4.3\n' > "$state_dir/opencode_ver"
    printf '1.5.21\n' > "$state_dir/agy_ver"
    printf '1.7.0\n' > "$state_dir/pi_ver"

    cat > "$dir/opencode" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then
    printf 'opencode %s\n' "\$(cat "$state_dir/opencode_ver")"
    exit 0
fi
printf 'opencode %s\n' "\$*" >> "$log_file"
if [ "$fail_opencode" = "1" ]; then
    printf 'MOCK_OPENCODE_ERR: cannot detect installation method\n' >&2
    exit 1
fi
printf 'v2.4.4\n' > "$state_dir/opencode_ver"
exit 0
EOF

    cat > "$dir/agy" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then
    cat "$state_dir/agy_ver"
    exit 0
fi
printf 'agy %s\n' "\$*" >> "$log_file"
exit 0
EOF

    cat > "$dir/pi" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then
    cat "$state_dir/pi_ver"
    exit 0
fi
printf 'pi %s\n' "\$*" >> "$log_file"
exit 0
EOF

    chmod +x "$dir/opencode" "$dir/agy" "$dir/pi"
}

create_mock_mise() {
    local bin_dir="$1"
    local data_dir="$2"
    local log_file="$3"
    local state_dir="$4"
    local managed_list="$5"
    local fail_tool="${6:-}"

    mkdir -p "$bin_dir" "$state_dir"
    printf '2.4.3\n' > "$state_dir/mise_opencode_ver"

    cat > "$bin_dir/mise" <<EOF
#!/bin/sh
sub="\$1"
shift
case "\$sub" in
    ls)
        tool=""
        for arg in "\$@"; do
            case "\$arg" in
                --*) ;;
                *) tool="\$arg" ;;
            esac
        done
        case " $managed_list " in
            *" \$tool "*)
                case "\$tool" in
                    claude) printf 'claude  2.1.333  /etc/mise/conf.d/omarchy-tools.toml  latest\n' ;;
                    codex) printf 'codex  0.172.0  /etc/mise/conf.d/omarchy-tools.toml  latest\n' ;;
                    opencode) printf 'opencode  %s  /etc/mise/conf.d/omarchy-tools.toml  latest\n' "\$(cat "$state_dir/mise_opencode_ver")" ;;
                    antigravity-cli) printf 'antigravity-cli  1.5.21  /etc/mise/conf.d/omarchy-tools.toml  latest\n' ;;
                    pi) printf 'pi  1.7.0  /etc/mise/conf.d/omarchy-tools.toml  latest\n' ;;
                    node) printf 'node  22.0.0  ~/.config/mise/config.toml  latest\n' ;;
                esac
                ;;
        esac
        exit 0
        ;;
    which)
        bin_name="\$1"
        case "\$bin_name" in
            claude)
                case " $managed_list " in
                    *" claude "*) printf '%s/command-wrappers/bin/claude\n' "$data_dir"; exit 0 ;;
                esac
                ;;
            codex)
                case " $managed_list " in
                    *" codex "*) printf '%s/command-wrappers/bin/codex\n' "$data_dir"; exit 0 ;;
                esac
                ;;
            opencode)
                case " $managed_list " in
                    *" opencode "*) printf '%s/installs/opencode/latest/node_modules/.bin/opencode\n' "$data_dir"; exit 0 ;;
                esac
                ;;
            agy)
                case " $managed_list " in
                    *" antigravity-cli "*) printf '%s/installs/antigravity-cli/latest/agy\n' "$data_dir"; exit 0 ;;
                esac
                ;;
            pi)
                case " $managed_list " in
                    *" pi "*) printf '%s/installs/pi/latest/pi/pi\n' "$data_dir"; exit 0 ;;
                esac
                ;;
        esac
        exit 1
        ;;
    upgrade)
        tool="\$1"
        printf 'mise upgrade %s\n' "\$tool" >> "$log_file"
        if [ -n "$fail_tool" ] && [ "\$tool" = "$fail_tool" ]; then
            printf 'MOCK_MISE_ERR: failed to upgrade %s\n' "\$tool" >&2
            exit 1
        fi
        if [ "\$tool" = "opencode" ]; then
            printf '2.4.4\n' > "$state_dir/mise_opencode_ver"
        fi
        exit 0
        ;;
esac
exit 1
EOF
    chmod +x "$bin_dir/mise"
}

prepare_home() {
    local home_dir="$1"
    mkdir -p "$home_dir/.config/bin"
    ln -sf "$UTILS" "$home_dir/.config/bin/utils.zsh"
}

# --- Scenario 1: Mise-managed (Omarchy-style) ---
case1="$TMP_ROOT/case1"
mkdir -p "$case1/home" "$case1/tools" \
    "$case1/mise/command-wrappers/bin" \
    "$case1/mise/installs/opencode/latest/node_modules/.bin" \
    "$case1/mise/installs/antigravity-cli/latest" \
    "$case1/mise/installs/pi/latest/pi"
prepare_home "$case1/home"
touch "$case1/log"
create_mock_gum "$case1/tools"
create_mock_npm "$case1/tools" "$case1/log"
create_mock_mise "$case1/tools" "$case1/mise" "$case1/log" "$case1/state" "claude codex opencode antigravity-cli pi"

for b in \
    "$case1/mise/command-wrappers/bin/claude" \
    "$case1/mise/command-wrappers/bin/codex" \
    "$case1/mise/installs/opencode/latest/node_modules/.bin/opencode" \
    "$case1/mise/installs/antigravity-cli/latest/agy" \
    "$case1/mise/installs/pi/latest/pi/pi"; do
    printf '#!/bin/sh\nprintf "UNEXPECTED_DIRECT_CALL %s %%s\\n" "\$*" >> "%s"\nexit 99\n' "$b" "$case1/log" > "$b"
    chmod +x "$b"
done

case1_path="$case1/tools:$case1/mise/command-wrappers/bin:$case1/mise/installs/opencode/latest/node_modules/.bin:$case1/mise/installs/antigravity-cli/latest:$case1/mise/installs/pi/latest/pi:$SYS_BIN"
out1=$(env -i HOME="$case1/home" MISE_DATA_DIR="$case1/mise" PATH="$case1_path" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
log1=$(<"$case1/log")

for tool in claude codex opencode antigravity-cli pi; do
    assert_contains "$log1" "mise upgrade $tool" "case1: expected mise upgrade for $tool"
done
assert_not_contains "$log1" "npm install" "case1: npm install must not run for mise-managed tools"
assert_not_contains "$log1" "UNEXPECTED_DIRECT_CALL" "case1: built-in updaters must not run for mise-managed tools"
assert_contains "$out1" "opencode,⬆️,2.4.3,2.4.4" "case1: opencode bump row"
assert_contains "$out1" "claude,➡️,2.1.333,2.1.333" "case1: claude unchanged row"
assert_contains "$out1" "codex,➡️,0.172.0,0.172.0" "case1: codex unchanged row"
assert_contains "$out1" "agy,➡️,1.5.21,1.5.21" "case1: agy unchanged row"
assert_contains "$out1" "pi,➡️,1.7.0,1.7.0" "case1: pi unchanged row"

# --- Scenario 2: Non-mise (macOS without mise) ---
case2="$TMP_ROOT/case2"
mkdir -p "$case2/home" "$case2/tools"
prepare_home "$case2/home"
touch "$case2/log"
create_mock_gum "$case2/tools"
create_mock_npm "$case2/tools" "$case2/log"
create_mock_cli_tools "$case2/tools" "$case2/log" "$case2/state"

out2=$(env -i HOME="$case2/home" PATH="$case2/tools:$SYS_BIN" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
log2=$(<"$case2/log")

assert_contains "$log2" "npm install -g @anthropic-ai/claude-code@latest" "case2: npm claude"
assert_contains "$log2" "npm install -g @openai/codex@latest" "case2: npm codex"
assert_contains "$log2" "opencode upgrade" "case2: opencode upgrade"
assert_contains "$log2" "agy update" "case2: agy update"
assert_contains "$log2" "pi update pi" "case2: pi update pi"
assert_contains "$out2" "opencode,⬆️,v2.4.3,v2.4.4" "case2: opencode bump row"

# --- Scenario 3: Mise installed for node only (macOS with mise node) ---
case3="$TMP_ROOT/case3"
mkdir -p "$case3/home" "$case3/tools" "$case3/mise/installs/node/latest/bin"
prepare_home "$case3/home"
touch "$case3/log"
create_mock_gum "$case3/tools"
create_mock_npm "$case3/mise/installs/node/latest/bin" "$case3/log"
create_mock_cli_tools "$case3/tools" "$case3/log" "$case3/state"
create_mock_mise "$case3/tools" "$case3/mise" "$case3/log" "$case3/state" "node"
printf '#!/bin/sh\nexit 0\n' > "$case3/mise/installs/node/latest/bin/claude"
printf '#!/bin/sh\nexit 0\n' > "$case3/mise/installs/node/latest/bin/codex"
chmod +x "$case3/mise/installs/node/latest/bin/claude" "$case3/mise/installs/node/latest/bin/codex"

case3_path="$case3/tools:$case3/mise/installs/node/latest/bin:$SYS_BIN"
out3=$(env -i HOME="$case3/home" MISE_DATA_DIR="$case3/mise" PATH="$case3_path" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
log3=$(<"$case3/log")

assert_not_contains "$log3" "mise upgrade" "case3: mise upgrade must not run when only node is mise-managed"
assert_contains "$log3" "npm install -g @anthropic-ai/claude-code@latest" "case3: npm claude"
assert_contains "$log3" "npm install -g @openai/codex@latest" "case3: npm codex"
assert_contains "$log3" "opencode upgrade" "case3: opencode upgrade"
assert_contains "$log3" "agy update" "case3: agy update"
assert_contains "$log3" "pi update pi" "case3: pi update pi"

# --- Scenario 4: Shadowed PATH (Homebrew/non-mise opencode precedes mise in PATH) ---
case4="$TMP_ROOT/case4"
mkdir -p "$case4/home" "$case4/homebrew/bin" "$case4/tools" "$case4/mise/installs/opencode/latest/node_modules/.bin"
prepare_home "$case4/home"
touch "$case4/log"
create_mock_gum "$case4/tools"
create_mock_npm "$case4/tools" "$case4/log"
create_mock_cli_tools "$case4/homebrew/bin" "$case4/log" "$case4/state"
create_mock_mise "$case4/tools" "$case4/mise" "$case4/log" "$case4/state" "opencode"
printf '#!/bin/sh\nexit 0\n' > "$case4/mise/installs/opencode/latest/node_modules/.bin/opencode"
chmod +x "$case4/mise/installs/opencode/latest/node_modules/.bin/opencode"

case4_path="$case4/homebrew/bin:$case4/tools:$case4/mise/installs/opencode/latest/node_modules/.bin:$SYS_BIN"

env -i HOME="$case4/home" MISE_DATA_DIR="$case4/mise" PATH="$case4_path" zsh -c '
    set -e
    source <(sed "/^# Run the updates/,\$d" "$1")
    if is_mise_managed_tool opencode opencode; then
        exit 1
    fi
' _ "$UPDATER" || fail "case4: is_mise_managed_tool must return non-zero when non-mise binary shadows PATH"

out4=$(env -i HOME="$case4/home" MISE_DATA_DIR="$case4/mise" PATH="$case4_path" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
log4=$(<"$case4/log")

assert_contains "$log4" "opencode upgrade" "case4: shadowed opencode should use built-in upgrade"
assert_not_contains "$log4" "mise upgrade opencode" "case4: shadowed opencode must not call mise upgrade"

# --- Scenario 5: Failure output surfacing (non-mise and mise) ---
case5a="$TMP_ROOT/case5a"
mkdir -p "$case5a/home" "$case5a/tools"
prepare_home "$case5a/home"
touch "$case5a/log"
create_mock_gum "$case5a/tools"
create_mock_npm "$case5a/tools" "$case5a/log"
create_mock_cli_tools "$case5a/tools" "$case5a/log" "$case5a/state" 1

out5a=$(env -i HOME="$case5a/home" PATH="$case5a/tools:$SYS_BIN" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
assert_contains "$out5a" "MOCK_OPENCODE_ERR: cannot detect installation method" "case5a: non-mise opencode error output surfaced"
assert_contains "$out5a" "opencode,❌,v2.4.3,Update Failed" "case5a: non-mise opencode summary failure row"

case5b="$TMP_ROOT/case5b"
mkdir -p "$case5b/home" "$case5b/tools" "$case5b/mise/installs/opencode/latest/node_modules/.bin"
prepare_home "$case5b/home"
touch "$case5b/log"
create_mock_gum "$case5b/tools"
create_mock_npm "$case5b/tools" "$case5b/log"
create_mock_mise "$case5b/tools" "$case5b/mise" "$case5b/log" "$case5b/state" "opencode" "opencode"
printf '#!/bin/sh\nexit 0\n' > "$case5b/mise/installs/opencode/latest/node_modules/.bin/opencode"
chmod +x "$case5b/mise/installs/opencode/latest/node_modules/.bin/opencode"

case5b_path="$case5b/tools:$case5b/mise/installs/opencode/latest/node_modules/.bin:$SYS_BIN"
out5b=$(env -i HOME="$case5b/home" MISE_DATA_DIR="$case5b/mise" PATH="$case5b_path" TERM=dumb TMUX= AI_UPDATE_IN_WINDOW= UPDATE_MODE=--non-interactive zsh "$UPDATER" </dev/null 2>&1)
assert_contains "$out5b" "MOCK_MISE_ERR: failed to upgrade opencode" "case5b: mise opencode error output surfaced"
assert_contains "$out5b" "opencode,❌,2.4.3,Update Failed" "case5b: mise opencode summary failure row"

print "PASS: ai update dispatch handles mise, non-mise, node-only mise, shadowed PATH, and failure output"
