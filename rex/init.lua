-- Rex for Mac runs these actions on the Mac, even in a session on a workbench.
-- on_host runs a command on the machine of the focused session, and rex.call goes
-- to that session's server, so the same actions work locally and on a workbench.
-- Plain rex.exec runs on the Mac, which keeps the Linear key there.

local TERMINAL = "com.superlogical.terminal"
local SETUP_STATUS_FILE = "worktree-setup.status"
local MINDOO_REPOSITORY = "Mindoo/mindoo"
local LINEAR_ENV_FILE = os.getenv("HOME") .. "/dev/dash/.env"
local PICK_UP_SKILL = "tim-bring-to-production"
local HOST_COMMAND_TIMEOUT_SECONDS = 20

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function output_lines(text)
  local lines = {}
  for line in text:gmatch("[^\r\n]+") do lines[#lines + 1] = line end
  return lines
end

local function shell_quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local BEGIN_MARKER = "~~REX-BEGIN~~"
local END_OF_LINE_MARKER = "~~REX-EOL~~"

-- Rex 1.0.1 has no rex.exec.session, so this runs the command in a hidden terminal of the
-- session instead. The terminal breaks long lines, so each output line ends in a marker.
local RUN_IN_TERMINAL = [==[
cd "${1:-$HOME}" || exit 97
shift
output=$("$@" 2>&1)
exit_code=$?
printf '%s\n' "]==] .. BEGIN_MARKER .. [==["
printf '%s\n' "$output" | sed 's/$/]==] .. END_OF_LINE_MARKER .. [==[/'
exit $exit_code
]==]

local function pause(seconds)
  if rex.sleep ~= nil then return rex.sleep(seconds) end
  rex.exec({ "sleep", tostring(seconds) })
end

local function exec_in_hidden_terminal(ctx, argv, cwd)
  local command = { "/bin/sh", "-c", 'exec "${SHELL:-/bin/sh}" -l -c "$0" _ "$@"', RUN_IN_TERMINAL, cwd }
  for _, argument in ipairs(argv) do command[#command + 1] = argument end
  local created, err = rex.session.new_block{
    flavor  = TERMINAL .. ".shell",
    options = { command = command, exit = { on_completion = false } },
  }
  if created == nil then return nil, err end
  local block_id = created.block_id
  local exit_code, waited = nil, 0
  while exit_code == nil and waited < HOST_COMMAND_TIMEOUT_SECONDS do
    local process = rex.block.call(TERMINAL, "process", { block_id = block_id })
    if process ~= nil and process.child == nil and process.last_exit ~= nil then
      exit_code = process.last_exit.exit_code or -1
    else
      pause(0.1)
      waited = waited + 0.1
    end
  end
  local text = rex.block.call(TERMINAL, "format", { block_id = block_id })
  rex.call("block.close", { session_id = ctx.session_id or rex.session_id, block_id = block_id })
  local content = text ~= nil and text.content or ""
  local _, begin_end = content:find(BEGIN_MARKER, 1, true)
  local body = begin_end ~= nil and content:sub(begin_end + 1) or ""
  body = body:gsub("[\r\n]", "")
  local lines = {}
  local start = 1
  while true do
    local from, to = body:find(END_OF_LINE_MARKER, start, true)
    if from == nil then break end
    lines[#lines + 1] = body:sub(start, from - 1)
    start = to + 1
  end
  return {
    ok        = exit_code == 0,
    code      = exit_code or -1,
    timed_out = exit_code == nil,
    output    = table.concat(lines, "\n"),
  }
end

local function directory_of_block(ctx)
  if ctx.block_id == nil then return nil end
  local reported = rex.block.call(TERMINAL, "pwd", { block_id = ctx.block_id })
  if reported ~= nil and reported.pwd ~= nil then
    return (reported.pwd:gsub("^file://[^/]*", ""))
  end
  return nil
end

-- Runs argv on the machine of the focused session, in the focused terminal's directory unless cwd is given.
local function on_host(ctx, argv, options)
  options = options or {}
  local result, err
  if rex.exec.session ~= nil then
    result, err = rex.exec.session(argv, {
      block   = options.cwd == nil and ctx.block_id or nil,
      cwd     = options.cwd,
      timeout = HOST_COMMAND_TIMEOUT_SECONDS,
    })
  else
    result, err = exec_in_hidden_terminal(ctx, argv, options.cwd or directory_of_block(ctx) or "")
  end
  if result == nil then error(err, 0) end
  if not result.ok and not options.allow_failure then
    error(table.concat(argv, " ") .. " failed:\n" .. result.output, 0)
  end
  return result
end

local function focused_directory(ctx)
  if ctx.block_id == nil then return nil end
  local reported = rex.block.call(TERMINAL, "pwd", { block_id = ctx.block_id })
  if reported ~= nil and reported.pwd ~= nil then
    return (reported.pwd:gsub("^file://[^/]*", ""))
  end
  local process = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  if process ~= nil and process.foreground ~= nil and process.foreground.cwd ~= nil then
    return process.foreground.cwd
  end
  return nil
end

local function main_checkout(ctx, directory)
  local argv = { "git", "rev-parse", "--path-format=absolute", "--git-common-dir" }
  local result
  if directory == nil then
    result = on_host(ctx, { "sh", "-c", 'cd && exec git -C "$1" rev-parse --path-format=absolute --git-common-dir', "_", MINDOO_REPOSITORY })
  else
    result = on_host(ctx, argv, { cwd = directory })
  end
  return (trim(result.output):gsub("/%.git/?$", ""))
end

-- Branches that no worktree has checked out, newest first, from both the local repository and origin.
local function unused_branches(ctx, repository)
  local result = on_host(ctx, {
    "sh", "-c",
    'git -C "$1" worktree list --porcelain | sed -n "s|^branch refs/heads/|checked-out |p"; '
      .. 'git -C "$1" for-each-ref --sort=-committerdate --format="ref %(refname:short) %(committerdate:relative)" refs/heads refs/remotes/origin',
    "_", repository,
  })
  local checked_out, branches, order = {}, {}, {}
  for _, line in ipairs(output_lines(result.output)) do
    local name = line:match("^checked%-out (%S+)")
    if name ~= nil then checked_out[name] = true end
    local ref, date = line:match("^ref (%S+) (.*)$")
    if ref ~= nil and ref ~= "origin" and ref ~= "origin/HEAD" and not ref:match("^origin/gh%-readonly%-queue/") then
      local is_local = ref:match("^origin/") == nil
      local branch = ref:gsub("^origin/", "")
      if branches[branch] then
        branches[branch].is_local = branches[branch].is_local or is_local
      else
        branches[branch] = { date = date, is_local = is_local }
        order[#order + 1] = branch
      end
    end
  end
  local unused = {}
  for _, branch in ipairs(order) do
    if not checked_out[branch] then
      unused[#unused + 1] = { name = branch, date = branches[branch].date, is_local = branches[branch].is_local }
    end
  end
  return unused
end

local function github_login(ctx)
  local result = on_host(ctx, { "gh", "api", "user", "--jq", ".login" }, { allow_failure = true })
  if not result.ok then return nil end
  local login = trim(result.output)
  if login == "" then return nil end
  return login
end

-- Runs in the first terminal of the new session, on the session's machine: creates the
-- worktree, starts its setup in a background Setup tab, then opens a shell in it.
local CREATE_WORKTREE = [==[
repository=$1 directory=$2 branch=$3 command=$4 name=$5 status_file=$6

stay_open() {
  printf '\n%s This tab stays open.\n' "$1"
  exec "${SHELL:-/bin/bash}" -l
}

start_point() {
  local default
  default=$(git -C "$repository" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
  default=${default#origin/}
  default=${default:-main}
  echo "Fetching origin/$default..." >&2
  git -C "$repository" fetch --quiet origin "$default" >&2 || echo "Could not fetch origin/$default; using the last known state." >&2
  echo "origin/$default"
}

if ! git -C "$repository" worktree list --porcelain | grep -qxF "worktree $directory"; then
  export HUSKY=0
  mkdir -p "$(dirname "$directory")"
  echo "Branch:   $branch"
  echo "Worktree: $directory"
  if git -C "$repository" show-ref --verify --quiet "refs/heads/$branch"; then
    git -C "$repository" worktree add "$directory" "$branch" || stay_open "git worktree add failed."
  elif git -C "$repository" ls-remote --exit-code --heads origin "$branch" >/dev/null; then
    git -C "$repository" fetch origin "$branch:refs/heads/$branch" || stay_open "Fetching $branch failed."
    git -C "$repository" worktree add "$directory" "$branch" || stay_open "git worktree add failed."
  else
    git -C "$repository" worktree add --no-track -b "$branch" "$directory" "$(start_point)" || stay_open "git worktree add failed."
  fi

  setup='
    if [ -f scripts/worktree/useNodeFromNvmrc.sh ] && grep -q "\"worktree\":" package.json; then
      . scripts/worktree/useNodeFromNvmrc.sh && pnpm worktree setup --foreground "$1"
    elif [ -f pnpm-lock.yaml ]; then pnpm install
    elif [ -f bun.lock ]; then bun install
    elif [ -f yarn.lock ]; then yarn install
    elif [ -f package-lock.json ]; then npm ci
    elif [ -f uv.lock ]; then uv sync
    fi
    status=$?
    echo "$status" > "$(git rev-parse --git-dir)/$2"
    if [ "$status" -ne 0 ]; then
      printf "\nSetup failed (exit %s). This tab stays open.\n" "$status"
      exec "${SHELL:-/bin/bash}" -l
    fi'
  rex window new Setup -c "$directory" --focus=false -- bash -c "$setup" _ "$name" "$status_file" >/dev/null \
    || echo "Could not open the Setup tab."
fi

cd "$directory" || stay_open "No directory $directory."
if [ -n "$command" ]; then
  "${SHELL:-/bin/bash}" -l -i -c "$command"
fi
exec "${SHELL:-/bin/bash}" -l
]==]

-- Creates (or reopens) the worktree for a branch or a new name and opens it as a session.
local function open_worktree_session(ctx, repository, target, command)
  local name = target.name or target.branch
  if not name:match("^[%w._/-]+$") or name:match("%.%.") or name:match("^/") then
    error("Refusing worktree name " .. name .. ": use letters, digits, '.', '_', '-' and '/'.", 0)
  end
  local branch = target.branch
  if branch == nil then
    branch = name
    if not name:find("/", 1, true) then
      local login = github_login(ctx)
      if login ~= nil then branch = login .. "/" .. name end
    end
  end
  local worktrees = repository:gsub("/[^/]+$", "") .. "/" .. repository:match("[^/]+$") .. "-worktrees"
  local directory = worktrees .. "/" .. name

  local created, err = rex.call("session.create", {
    label = name,
    initial_windows = { {
      window_label = "Shell",
      layout = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        options = {
          cwd     = repository,
          command = { "bash", "-c", CREATE_WORKTREE, "_", repository, directory, branch, command or "", name, SETUP_STATUS_FILE },
        },
      },
    } },
  })
  if created == nil then error(err, 0) end
  rex.client.queue("session.select", { session_id = created.session_id })
end

local function pick_worktree_target(directory, branches)
  local items = {}
  for _, branch in ipairs(branches) do
    items[#items + 1] = {
      id       = branch.name,
      icon     = "branch",
      subtitle = branch.date,
      detail   = branch.is_local and "local" or "origin",
    }
  end
  local picked, why = rex.ui.pick{
    title       = "New worktree in " .. directory:match("[^/]+$"),
    placeholder = "Pick a branch, or type a name for a new one",
    items       = items,
    allow_other = true,
  }
  if picked == nil then
    if why ~= "cancelled" then error("No answer from the branch picker: " .. why, 0) end
    return nil
  end
  if type(picked) == "table" then
    local name = trim(picked.text)
    if name == "" then return nil end
    return { name = name }
  end
  return { branch = picked }
end

rex.action{
  name        = "new_worktree",
  title       = "Mindoo: New Worktree Session",
  description = "Pick a branch or type a name, create a git worktree for the focused terminal's repo, and open it as a session",
  keywords    = "worktree git branch new create",
  run         = function(ctx, args)
    local repository = main_checkout(ctx, focused_directory(ctx))
    local target = pick_worktree_target(repository, unused_branches(ctx, repository))
    if target == nil then return end
    open_worktree_session(ctx, repository, target, nil)
  end,
}

local function linear_api_key()
  local from_environment = os.getenv("LINEAR_API_KEY")
  if from_environment ~= nil and from_environment ~= "" then return from_environment end
  local file = io.open(LINEAR_ENV_FILE, "r")
  if file == nil then return nil end
  for line in file:lines() do
    local key = line:match("^LINEAR_API_KEY=[\"']?([^\"']+)")
    if key ~= nil then
      file:close()
      return trim(key)
    end
  end
  file:close()
  return nil
end

local READY_ISSUES_QUERY = [[
{ viewer { assignedIssues(first: 50, orderBy: updatedAt,
    filter: { state: { type: { eq: "unstarted" } } }) {
  nodes { identifier title branchName state { name } } } } }
]]

local function linear(api_key, query)
  local result, err = rex.exec({
    "curl", "--silent", "--show-error", "--fail-with-body", "--max-time", "15",
    "https://api.linear.app/graphql",
    "--header", "Authorization: " .. api_key,
    "--header", "Content-Type: application/json",
    "--data", "@-",
  }, { stdin = rex.json.encode({ query = query }), timeout = 20 })
  if result == nil then error(err, 0) end
  if not result.ok then error("Linear request failed: " .. trim(result.stderr .. result.stdout), 0) end
  local body = rex.json.decode(result.stdout)
  if body.errors ~= nil then error("Linear: " .. body.errors[1].message, 0) end
  return body.data
end

local function identifier_for(reference)
  if reference:find("-", 1, true) then return reference:upper() end
  return "M-" .. reference
end

local function choose_issue()
  local api_key = linear_api_key()
  if api_key == nil then
    local typed = rex.ui.input{ title = "Linear issue", placeholder = "1234 or M-1234 (no LINEAR_API_KEY, so no list)" }
    if typed == nil or trim(typed) == "" then return nil end
    local identifier = identifier_for(trim(typed))
    return { identifier = identifier, branchName = identifier:lower() }
  end
  local issues = linear(api_key, READY_ISSUES_QUERY).viewer.assignedIssues.nodes
  if #issues == 0 then error("No issues assigned to you in a ready state.", 0) end
  local items = {}
  for _, issue in ipairs(issues) do
    items[#items + 1] = { id = issue.identifier, title = issue.title, subtitle = issue.identifier, detail = issue.state.name, icon = "ticket" }
  end
  local picked, why = rex.ui.pick{ title = "Pick a ready issue", items = items }
  if picked == nil then
    if why ~= "cancelled" then error("No answer from the issue picker: " .. why, 0) end
    return nil
  end
  for _, issue in ipairs(issues) do
    if issue.identifier == picked then return issue end
  end
  return nil
end

rex.action{
  name        = "pick_up_issue",
  title       = "Mindoo: Pick Up Linear Issue",
  description = "Pick a ready Linear issue, open its worktree as a session, and start Claude Code on it",
  keywords    = "linear issue ticket worktree claude",
  run         = function(ctx, args)
    local issue = choose_issue()
    if issue == nil then return end
    local repository = main_checkout(ctx, nil)
    local prompt = "Use the " .. PICK_UP_SKILL .. " skill on " .. issue.identifier
    open_worktree_session(ctx, repository, { name = issue.branchName }, "claude " .. shell_quote(prompt))
  end,
}

rex.action{
  name        = "open_in_vscode",
  title       = "Mindoo: Open Worktree in VS Code",
  description = "Open the git worktree of the focused terminal in VS Code, over Remote SSH when the session is on another machine",
  keywords    = "vscode code editor open worktree",
  run         = function(ctx, args)
    local directory = focused_directory(ctx)
    if directory == nil then error("Focus a terminal first.", 0) end
    local root = on_host(ctx, { "git", "rev-parse", "--show-toplevel" }, { allow_failure = true })
    if root.ok then directory = trim(root.output) end
    local remote_host = trim(on_host(ctx, { "hostname" }).output)
    local local_host = rex.exec({ "hostname" }, { timeout = 5 })
    local argv
    if local_host ~= nil and trim(local_host.stdout) == remote_host then
      argv = { "open", "-a", "Visual Studio Code", directory }
    else
      argv = { "open", "vscode://vscode-remote/ssh-remote+" .. remote_host .. directory }
    end
    local result, err = rex.exec(argv, { timeout = 10 })
    if result == nil then error(err, 0) end
    if not result.ok then error(result.stderr, 0) end
  end,
}

rex.bind("shift+cmd+o", "open_in_vscode")

-- The two actions below only work on the Mac: they need macOS, the Keychain and scripts in ~/.local/bin there.
local REX_CLI = os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

rex.action{
  name        = "start_manager",
  title       = "Mindoo: Start Worktree Manager",
  description = "Open the Manager session, which watches worktrees, babysits their pull requests and removes merged ones",
  keywords    = "worktree manager health babysit",
  run         = function(ctx, args)
    local r, err = rex.exec({ os.getenv("HOME") .. "/.local/bin/rex-manager", "start" }, { timeout = 20 })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stderr, 0) end
  end,
}

rex.action{
  name        = "browser_login",
  title       = "Mindoo: Open Local App Signed In",
  description = "Open terminal-browser beside the focused terminal on its checkout's local dev app and sign in as tim@mindoo.ai",
  keywords    = "browser login sign in local dev app terminal-browser",
  run         = function(ctx, args)
    local directory = focused_directory(ctx) or os.getenv("HOME")
    local command = { REX_CLI, "split", "--split=right", "--ratio", "50", "-c", directory }
    if ctx.block_id ~= nil then
      command[#command + 1] = "-b"
      command[#command + 1] = ctx.block_id
    end
    command[#command + 1] = "--"
    command[#command + 1] = os.getenv("HOME") .. "/.local/bin/rex-browser-login"
    command[#command + 1] = directory
    local r, err = rex.exec(command, { timeout = 10 })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stderr, 0) end
  end,
}
