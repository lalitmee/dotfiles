#!/usr/bin/env bash

# Set default values for variables if they are not set
if [[ -z $STOW_FOLDERS ]]; then
    STOW_FOLDERS="bat,bin,fzf,git,lsd,nvim,ripgrep,rofi,s,stylua,tmux,tmuxinator,vimium,zed,zsh"
fi

if [[ -z $DOTFILES ]]; then
    DOTFILES=$HOME/dotfiles
fi

# Navigate to dotfiles directory and stow the folders
pushd "$DOTFILES" || exit
for folder in $(echo "$STOW_FOLDERS" | sed "s/,/ /g"); do
    stow -D "$folder"
    stow "$folder"
done
popd || exit
