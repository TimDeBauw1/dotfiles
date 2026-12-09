#!/bin/bash
# Sets up zsh and git on a Debian workbench. The workbench baseline runs this once, as me, when it clones the repository.
set -euo pipefail

dotfiles=$(cd "$(dirname "$0")" && pwd)
plugins="$HOME/.zsh"

clone() {
	test -d "$plugins/$1" || git clone --depth=1 "https://github.com/$2.git" "$plugins/$1"
}

sudo apt-get install --yes fzf zsh

mkdir -p "$plugins" "$HOME/.config/git" "$HOME/.config/rex"
clone powerlevel10k romkatv/powerlevel10k
clone zsh-autosuggestions zsh-users/zsh-autosuggestions
clone zsh-completions zsh-users/zsh-completions
clone zsh-history-substring-search zsh-users/zsh-history-substring-search
clone zsh-syntax-highlighting zsh-users/zsh-syntax-highlighting

ln -sf "$dotfiles/zshrc" "$HOME/.zshrc"
ln -sf "$dotfiles/p10k.zsh" "$HOME/.p10k.zsh"
ln -sf "$dotfiles/gitconfig" "$HOME/.gitconfig"
ln -sf "$dotfiles/gitignore" "$HOME/.config/git/ignore"
ln -sf "$dotfiles/rex/init.lua" "$HOME/.config/rex/init.lua"

mkdir -p "$HOME/.claude/skills" "$HOME/.claude/themes"
ln -sf "$dotfiles/claude/keybindings.json" "$HOME/.claude/keybindings.json"
ln -sf "$dotfiles/claude/statusline.sh" "$HOME/.claude/statusline.sh"
ln -sf "$dotfiles/claude/statusline-command.sh" "$HOME/.claude/statusline-command.sh"
ln -sf "$dotfiles/claude/themes/orca.json" "$HOME/.claude/themes/orca.json"
for skill in "$dotfiles"/claude/skills/*/; do
	ln -sfn "${skill%/}" "$HOME/.claude/skills/$(basename "$skill")"
done
# Claude Code writes to settings.json itself, so merge into it instead of linking it.
settings="$HOME/.claude/settings.json"
if test -f "$settings"; then
	jq --slurp '.[0] * .[1]' "$settings" "$dotfiles/claude/settings.json" > "$settings.new"
	mv "$settings.new" "$settings"
else
	cp "$dotfiles/claude/settings.json" "$settings"
fi

sudo chsh --shell /bin/zsh "$USER"
