# Ubuntu's /etc/zsh/zshrc runs compinit before ~/.zshrc. That pre-sets
# _comp_setup, which makes znap's first-prompt compinit hook skip its real
# compinit run and flush queued compdefs (e.g. zoxide's `z`) into its own
# stub — breaking `z <TAB>` in every fresh shell. Let znap own compinit.
skip_global_compinit=1

#-------------------------------------------------------------------------------
# # NOTE: Helper function {{{
#-------------------------------------------------------------------------------

# Appends a directory to the PATH environment variable if it exists and is not already present
# Args:
#   $1 (string): The directory to append to PATH
append_to_path() {
    local dir="$1"
    if [[ -d "$dir" && ":$PATH:" != *":$dir:"* ]]; then
        export PATH="$dir:$PATH"
    fi
}

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: XDG configuration home {{{
#-------------------------------------------------------------------------------

# Restore host cache directory if running under AppImage runtimes (e.g. Ghostty)
if [[ -n $HOST_XDG_CACHE_HOME ]]; then
    export XDG_CACHE_HOME="$HOST_XDG_CACHE_HOME"
elif [[ -z $XDG_CACHE_HOME ]]; then
    export XDG_CACHE_HOME="$HOME/.cache"
fi

if [[ -z $XDG_CONFIG_HOME ]]; then
    export XDG_CONFIG_HOME="$HOME/.config"
fi

if [[ -z $XDG_DATA_HOME ]]; then
    export XDG_DATA_HOME="$HOME/.local/share"
fi

if [[ -z $XDG_STATE_HOME ]]; then
    export XDG_STATE_HOME="$HOME/.local/state"
fi

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: terminal {{{
#-------------------------------------------------------------------------------

export LANG="en_US.UTF-8"
export LC_CTYPE="en_US.UTF-8"
# Preserve TERM supplied by the terminal emulator or tmux.

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: editor {{{
#-------------------------------------------------------------------------------

export EDITOR="nvim"
export GIT_EDITOR="nvim"
export NVIM_LOG_FILE_PATH="$HOME/.logs/nvim"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: fzf {{{
#-------------------------------------------------------------------------------

# sourcing fzf scripts
[[ -f ~/.fzf.zsh ]] && source ~/.fzf.zsh

# fzf config
[[ -f ~/.fzf_config ]] && source ~/.fzf_config

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: exporting path {{{
#-------------------------------------------------------------------------------

# rofi
append_to_path "$HOME/.config/rofi/scripts"

# doom-emacs
append_to_path "$HOME/.config/emacs/bin"

# local scripts
append_to_path "$HOME/.local/bin"

# .config scripts
append_to_path "$HOME/.config/bin"

# cargo
append_to_path "$HOME/.cargo/bin"
[[ -f "$HOME/.cargo/env" ]] && source "$HOME/.cargo/env"

# go
export GOPATH="$HOME/go"
[[ -n "$GOROOT" ]] && append_to_path "$GOROOT/bin"
append_to_path "$GOPATH/bin"

# # deno
# export DENO_INSTALL="$HOME/.deno"
# append_to_path "$DENO_INSTALL/bin"

# pyenv
export PYENV_ROOT="$HOME/.pyenv"
append_to_path "$PYENV_ROOT/bin"

# macOS user Python user-base bin (pip / pipx fallback)
if [[ "$OSTYPE" == darwin* ]]; then
    for py_bin in "$HOME"/Library/Python/*/bin(Nn); do
        append_to_path "$py_bin"
    done
fi

# # yarn
# append_to_path "$HOME/.yarn/bin"
# append_to_path "$HOME/.config/yarn/global/node_modules/.bin"

# # rbenv
# append_to_path "$HOME/.rbenv/bin"

# atuin
append_to_path "$HOME/.atuin/bin"
[[ -f "$HOME/.atuin/bin/env" ]] && source "$HOME/.atuin/bin/env"

# fnm (stable node/npm/npx; ~/.local/share/fnm itself has no bin dir)
append_to_path "$HOME/.local/share/fnm/aliases/default/bin"

# Homebrew
append_to_path "/home/linuxbrew/.linuxbrew/bin"

# Omarchy's bootstrap is shell-compatible; its interactive Bash rc is not.
[[ -r /usr/share/omarchy/default/bash/env-bootstrap ]] && source /usr/share/omarchy/default/bash/env-bootstrap

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: s search {{{
#         for s-search from the terminal
#-------------------------------------------------------------------------------

if [[ -f "$GOPATH/src/github.com/zquestz/s/autocomplete/s-completion.bash" ]]; then
    source "$GOPATH/src/github.com/zquestz/s/autocomplete/s-completion.bash"
fi

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: ruby for mac {{{
#-------------------------------------------------------------------------------

if [[ -d "/opt/homebrew/opt/ruby/bin" ]]; then
    append_to_path "/opt/homebrew/opt/ruby/bin"
    export LDFLAGS="-L/opt/homebrew/opt/ruby/lib"
    export CPPFLAGS="-I/opt/homebrew/opt/ruby/include"
fi

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: ripgrep {{{
#-------------------------------------------------------------------------------

export RIPGREP_CONFIG_PATH="$HOME/.config/ripgrep/config"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: flutter {{{
#-------------------------------------------------------------------------------

append_to_path "$HOME/development/flutter/bin"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: android-studio {{{
#-------------------------------------------------------------------------------

if [[ "$OSTYPE" == darwin* ]]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
    export ANDROID_SDK_ROOT="$ANDROID_HOME"

    if [[ -d "/Applications/Android Studio.app/Contents/jbr/Contents/Home" ]]; then
        export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
        append_to_path "$JAVA_HOME/bin"
    fi
else
    export ANDROID_HOME="$HOME/Android/Sdk"
    export ANDROID_SDK_ROOT="$ANDROID_HOME"

    if [[ -d "$HOME/.local/share/android-studio/jbr" ]]; then
        export JAVA_HOME="$HOME/.local/share/android-studio/jbr"
        append_to_path "$JAVA_HOME/bin"
    fi

    # for running android studio from anywhere
    append_to_path "$HOME/.local/share/android-studio/bin"
    append_to_path "$HOME/android-studio/bin"
fi

# for setting the tools of android sdk
append_to_path "$ANDROID_HOME/cmdline-tools/latest/bin"
append_to_path "$ANDROID_HOME/emulator"
append_to_path "$ANDROID_HOME/platform-tools"
append_to_path "$ANDROID_HOME/tools"
append_to_path "$ANDROID_HOME/tools/bin"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: neovim as man pager {{{
#-------------------------------------------------------------------------------

export MANPAGER='nvim +Man!'
# export PAGER='nvimpager'

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: AI in terminal {{{
#-------------------------------------------------------------------------------

append_to_path "$HOME/.opencode/bin"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: neovim version manager {{{
#-------------------------------------------------------------------------------

append_to_path "$HOME/.local/share/bob/bin"
[[ -f "$HOME/.local/share/bob/env/env.sh" ]] && . "$HOME/.local/share/bob/env/env.sh"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: AI envs {{{
#-------------------------------------------------------------------------------

export DEFAULT_MINIMUM_TOKENS=6000

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

#-------------------------------------------------------------------------------
# # NOTE: antigravity {{{
#-------------------------------------------------------------------------------

append_to_path "$HOME/.antigravity/antigravity/bin"
append_to_path "$HOME/.local/share/antigravity-ide/bin"

#-------------------------------------------------------------------------------
# }}}
#-------------------------------------------------------------------------------

# vim:fdm=marker
