# dotfiles

zsh and git settings for a Mindoo workbench. The workbench baseline clones this repository to `~/dotfiles` on the first boot and runs `install.sh`.

After a change, run `git -C ~/dotfiles pull && ~/dotfiles/install.sh` on the workbench.

`claude/` holds the Claude Code settings, keybindings, statusline, theme and skills that aren’t specific to Mindoo. `install.sh` links them into `~/.claude` and merges `claude/settings.json` into `~/.claude/settings.json`.

`after-login.sh` runs when `workbench-setup` runs, after `gh auth login`. It installs the private `mindoo-claude` repository, which holds the Mindoo-specific Claude Code settings and skills.
