# dotfiles

zsh and git settings for a Mindoo workbench. The `tim` flavour (`pnpm workbench up <name> --flavour tim`) clones this repository to `~/dotfiles` and runs `install.sh`; `pnpm workbench update <name>` pulls it and runs `install.sh` again.

After a change, run `pnpm workbench update <name>`, or `git -C ~/dotfiles pull && ~/dotfiles/install.sh` on the workbench.

`claude/` holds the Claude Code settings, keybindings, statusline, theme and skills that aren’t specific to Mindoo. `install.sh` links them into `~/.claude` and merges `claude/settings.json` into `~/.claude/settings.json`.

`after-login.sh` runs when `workbench-setup` runs, after `gh auth login`. It installs the private `mindoo-claude` repository, which holds the Mindoo-specific Claude Code settings and skills.

`rex/init.lua` defines my Rex actions: New Worktree Session, Pick Up Linear Issue and Open Worktree in VS Code. They work in a session on the Mac and in a session on a workbench. `install.sh` links the file to `~/.config/rex/init.lua`. On the Mac, link it by hand: `ln -sf ~/dotfiles/rex/init.lua ~/.config/rex/init.lua && rex config reload`.
