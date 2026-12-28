-- Rex configuration, migrated from Herdr and Ghostty.
-- Neither source binds any keys, so there are no bindings to migrate.
-- cmd+k keeps Rex's default (session picker).

local review_open = os.getenv("HOME") .. "/.local/bin/review-open"

-- Open the Neovim review tab for an agent's worktree branch (see review-open). With several agent
-- worktrees, asks which one.
rex.action{
  name = "review_open",
  title = "Review Agent Branch",
  description = "Open an agent worktree branch in a Neovim codediff review tab",
  keywords = "review diff agent worktree",
  run = function(ctx, args)
    local listed, err = rex.exec({ review_open, "--list" }, { timeout = 10 })
    if listed == nil then error(err, 0) end
    if not listed.ok then error(listed.stderr, 0) end

    local items = {}
    for line in listed.stdout:gmatch("[^\n]+") do
      local path, branch, base = line:match("^(.-)\t(.-)\t(.*)$")
      if path then
        items[#items + 1] = {
          id = path,
          title = branch,
          subtitle = "against " .. base .. " · " .. path,
          icon = "branch",
        }
      end
    end
    if #items == 0 then error("no agent worktrees with review config", 0) end

    local path = items[1].id
    if #items > 1 then
      path = rex.ui.pick{ title = "Review agent branch", placeholder = "Filter branches", items = items }
      if path == nil then return end
    end

    local opened, open_err = rex.exec({ review_open, "--focus", path }, { timeout = 20 })
    if opened == nil then error(open_err, 0) end
    if not opened.ok then error(opened.stderr, 0) end
    return { output = opened.stderr }
  end,
}

local prwatch = os.getenv("HOME") .. "/go/bin/prwatch"
local prwatch_label = "prwatch"
local terminal = "com.superlogical.terminal"

-- prwatch refuses to start while another prwatch runs, and a pane that Rex closed takes a moment
-- to exit. Wait for the old one (up to 3 seconds) before starting.
local prwatch_start = [[
i=0
while pgrep -x prwatch >/dev/null && [ "$i" -lt 30 ]; do
  sleep 0.1
  i=$((i + 1))
done
exec "$0"
]]

-- Call fn(win, layer, block) for each floating pane labeled prwatch in a session view.
local function each_prwatch_layer(view, fn)
  for _, win in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(win.layers or {}) do
      for _, block in ipairs(layer.kind ~= "tiled" and layer.blocks or {}) do
        if block.label == prwatch_label then
          fn(win, layer, block)
          break
        end
      end
    end
  end
end

-- The rex CLI. The server runs actions with a bare PATH that lacks it, so look where the Mac app
-- installs it.
local function find_rex()
  local home = os.getenv("HOME")
  for _, path in ipairs{
    home .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
    "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
  } do
    local file = io.open(path)
    if file then
      file:close()
      return path
    end
  end
  return "rex"
end

-- Call the server API in another session. An action only reaches its own session through
-- rex.session, so this goes through the CLI.
local function call_in_session(session_id, method, args)
  local r = rex.exec(
    { find_rex(), "api", "call", "-s", session_id, method, rex.json.encode(args) },
    { timeout = 5 })
  return r and r.ok and rex.json.decode(r.stdout) or nil
end

-- Toggle prwatch in a floating pane over the current tab. The first press starts it. While it has
-- focus, the key minimizes it and prwatch keeps running. Otherwise the key brings it back to the
-- front. Quitting prwatch closes the pane.
--
-- prwatch runs once per machine, so there is one overlay for all sessions: pressing the key in
-- another tab or session closes the overlay where it was and starts prwatch again in this tab.
rex.action{
  name = "prwatch_overlay",
  title = "Toggle prwatch Overlay",
  description = "Show or hide prwatch in a floating pane over the current tab",
  keywords = "prwatch pr pull request review overlay float",
  run = function(ctx, args)
    local here, err = rex.session.view{}
    if here == nil then error(err, 0) end

    -- This tab's overlay, when its prwatch still runs. Stale ones are collected to close.
    local current
    local stale = {}
    each_prwatch_layer(here, function(win, layer, block)
      local process = win.window_id == here.active_window_id and current == nil
        and rex.block.call(terminal, "process", { block_id = block.block_id })
      if process and process.child then
        current = { layer = layer, focused = block.block_id == win.focused_block_id }
      else
        stale[#stale + 1] = layer.layer_id
      end
    end)

    if current then
      local shown = current.layer.state ~= "minimized" and current.focused
      local _, state_err = rex.session.set_layer_state{
        layer_id = current.layer.layer_id,
        state = shown and "minimized" or "normal",
        focus = not shown,
      }
      if state_err ~= nil then error(state_err, 0) end
      return
    end

    -- Starting here: close every other overlay first, in this session and the others.
    for _, layer_id in ipairs(stale) do
      rex.session.close_layer{ layer_id = layer_id }
    end
    local listed = rex.call("session.list")
    for _, session in ipairs(listed and listed.sessions or {}) do
      local sid = session.session_id
      if sid ~= here.session_id then
        each_prwatch_layer(call_in_session(sid, "session.view", {}), function(_, layer)
          call_in_session(sid, "session.close_layer", { layer_id = layer.layer_id })
        end)
      end
    end

    local _, layer_err = rex.session.new_layer{
      bounds = { 0.1, 0.08, 0.8, 0.84 },
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = prwatch_label,
          options = { command = { "sh", "-c", prwatch_start, prwatch } },
        },
      },
    }
    if layer_err ~= nil then error(layer_err, 0) end
  end,
}

rex.bind("ctrl+cmd+p", "prwatch_overlay")
