#!/usr/bin/env bash
# Claude Code status line.
# Left:  git branch (green) + context-window usage bar + percentage.
# Right: APP_ORIGIN from the project's nested app/.env.local (if present), right-aligned.

input=$(cat)
dir=$(echo "$input" | jq -r '.workspace.current_dir')

branch=$(
	cd "$dir" 2>/dev/null &&
		git -c core.useBuiltinFSMonitor=false rev-parse --abbrev-ref HEAD 2>/dev/null ||
		echo ''
)

PCT=$(echo "$input" | jq -r '(.context_window.used_percentage // 0) | floor')

BAR_WIDTH=10
FILLED=$((PCT * BAR_WIDTH / 100))
if [ "$FILLED" -gt "$BAR_WIDTH" ]; then
	FILLED=$BAR_WIDTH
fi
if [ "$FILLED" -lt 0 ]; then
	FILLED=0
fi
EMPTY=$((BAR_WIDTH - FILLED))

BAR=""
if [ "$FILLED" -gt 0 ]; then
	printf -v FILL "%${FILLED}s"
	BAR="${FILL// /▓}"
fi
if [ "$EMPTY" -gt 0 ]; then
	printf -v PAD "%${EMPTY}s"
	BAR="${BAR}${PAD// /░}"
fi

appOrigin=""
envFile="$dir/app/.env.local"
if [ -f "$envFile" ]; then
	appOrigin=$(grep -m1 '^APP_ORIGIN=' "$envFile" | cut -d= -f2- | tr -d '"'"'"'[:space:]')
	appOrigin=${appOrigin#http://}
	appOrigin=${appOrigin#https://}
fi

line=""
if [ -n "$branch" ]; then
	line=$(printf $'\033[32m%s\033[0m' "$branch")
fi
line="${line}  ${BAR} ${PCT}%"
if [ -n "$appOrigin" ]; then
	line="${line}  $(printf $'\033[90m%s\033[0m' "$appOrigin")"
fi
printf '%s' "$line"
