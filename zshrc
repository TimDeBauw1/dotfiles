if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

source ~/.zsh/powerlevel10k/powerlevel10k.zsh-theme
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt share_history hist_ignore_all_dups

fpath=(~/.zsh/zsh-completions/src $fpath)
autoload -Uz compinit
if [[ -n ~/.zcompdump(#qN.mh-24) ]]; then
  compinit -C
else
  compinit
fi

source ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh
source ~/.zsh/zsh-history-substring-search/zsh-history-substring-search.zsh
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down

export PATH="$HOME/.local/bin:$PATH"

alias gl="git pull"
alias gp="git push"
alias gcam="git commit -am"
alias ga="git add"
alias gcb="git checkout -b"
alias gcm="git checkout main"
alias grm="git rebase origin/main"
alias grc="git rebase --continue"
alias cc="claude --dangerously-skip-permissions"
alias node-kill="pkill -9 -x node"

# Sourcing nvm.sh costs about 200 ms, so put the default Node on PATH and load nvm on first use.
export NVM_DIR="$HOME/.nvm"
if [[ -r "$NVM_DIR/alias/default" ]]; then
  _nvm_default="$(<"$NVM_DIR/alias/default")"
  _nvm_dirs=("$NVM_DIR"/versions/node/v${_nvm_default#v}*(N/n))
  if (( ${#_nvm_dirs} )); then
    export PATH="${_nvm_dirs[-1]}/bin:$PATH"
  else
    source "$NVM_DIR/nvm.sh"
  fi
  unset _nvm_default _nvm_dirs
fi
nvm() {
  unfunction nvm
  source "$NVM_DIR/nvm.sh"
  nvm "$@"
}

source ~/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
