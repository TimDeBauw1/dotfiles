#!/bin/bash
# Sets up zsh and git on a Debian workbench. The workbench baseline runs this once, as me, when it clones the repository.
set -euo pipefail

dotfiles=$(cd "$(dirname "$0")" && pwd)
plugins="$HOME/.zsh"

clone() {
	test -d "$plugins/$1" || git clone --depth=1 "https://github.com/$2.git" "$plugins/$1"
}

sudo apt-get install --yes fzf zsh

mkdir -p "$plugins" "$HOME/.config/git"
clone powerlevel10k romkatv/powerlevel10k
clone zsh-autosuggestions zsh-users/zsh-autosuggestions
clone zsh-completions zsh-users/zsh-completions
clone zsh-history-substring-search zsh-users/zsh-history-substring-search
clone zsh-syntax-highlighting zsh-users/zsh-syntax-highlighting

ln -sf "$dotfiles/zshrc" "$HOME/.zshrc"
ln -sf "$dotfiles/p10k.zsh" "$HOME/.p10k.zsh"
ln -sf "$dotfiles/gitconfig" "$HOME/.gitconfig"
ln -sf "$dotfiles/gitignore" "$HOME/.config/git/ignore"

sudo chsh --shell /bin/zsh "$USER"
