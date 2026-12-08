-- Rex configuration, migrated from Herdr and Ghostty.
-- Neither source binds any keys, so there are no bindings to migrate.
-- cmd+k keeps Rex's default (session picker).

local review_open = os.getenv("HOME") .. "/.local/bin/review-open"

-- Open the Neovim review tab for an agent's worktree branch (see review-open). With several agent
-- worktrees, asks which one.
rex.action{
  name = "review_open",
  title = "Review Agent Branch",
  description = "Open an agent worktree branch in a Neovim diffview review tab",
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
