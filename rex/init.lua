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

-- Toggle prwatch in a floating pane over the current tab. The first press starts it. While it has
-- focus, the key minimizes it and prwatch keeps running. Otherwise the key brings it back to the
-- front. Quitting prwatch closes the pane.
rex.action{
  name = "prwatch_overlay",
  title = "Toggle prwatch Overlay",
  description = "Show or hide prwatch in a floating pane over the current tab",
  keywords = "prwatch pr pull request review overlay float",
  run = function(ctx, args)
    local view, err = rex.session.view{}
    if view == nil then error(err, 0) end

    for _, win in ipairs(view.windows or {}) do
      if win.window_id == view.active_window_id then
        for _, layer in ipairs(win.layers or {}) do
          for _, block in ipairs(layer.kind ~= "tiled" and layer.blocks or {}) do
            if block.label == prwatch_label then
              local shown = layer.state ~= "minimized" and block.block_id == win.focused_block_id
              local _, state_err = rex.session.set_layer_state{
                layer_id = layer.layer_id,
                state = shown and "minimized" or "normal",
                focus = not shown,
              }
              if state_err ~= nil then error(state_err, 0) end
              return
            end
          end
        end
      end
    end

    local _, layer_err = rex.session.new_layer{
      bounds = { 0.1, 0.08, 0.8, 0.84 },
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = prwatch_label,
          options = { command = { prwatch } },
        },
      },
    }
    if layer_err ~= nil then error(layer_err, 0) end
  end,
}

rex.bind("ctrl+cmd+p", "prwatch_overlay")
