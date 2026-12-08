#!/bin/bash
# workbench-setup runs this after gh auth login, so it can clone private repositories.
set -euo pipefail

private="$HOME/mindoo-claude"
test -d "$private" || gh repo clone TimDeBauw1/mindoo-claude "$private"
git -C "$private" pull --ff-only
"$private/install.sh"
