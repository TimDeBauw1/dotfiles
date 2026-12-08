#!/bin/bash
input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# ANSI color codes
reset='\033[0m'
blue_bold='\033[1;38;5;39m'   # anchor segment: bold, color 39 (bright cyan-blue)
dim_purple='\033[38;5;103m'   # shortened parent segments: color 103
green='\033[38;5;76m'         # git branch: green
yellow='\033[38;5;220m'       # dirty count: yellow

# Replace home directory with ~
home="$HOME"
short_cwd="${cwd/#$home/~}"

# Split path into segments
IFS='/' read -ra segments <<< "$short_cwd"

# Shortened path: parent segments = first two chars (no ellipsis), last = full bold blue.
dir_display=""
total=${#segments[@]}
for (( i=0; i<total; i++ )); do
  seg="${segments[$i]}"
  if [ -z "$seg" ]; then
    continue
  fi
  if (( i == total - 1 )); then
    dir_display="${dir_display}${seg}"
  else
    dir_display="${dir_display}${seg:0:2}/"
  fi
done

# Git branch and dirty count
branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)
git_part=""
if [ -n "$branch" ]; then
  git_part=" ${green}${branch}${reset}"
fi

ctx_part=""
if [ -n "$used_pct" ]; then
  ctx_part=" | ctx: $(printf '%.0f' "$used_pct")%"
fi

printf "${dir_display}${git_part}${ctx_part}"
