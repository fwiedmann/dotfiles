-- Review an agent's worktree branch in codediff with agent-review.nvim and send rounds to the agent's
-- Rex pane (config/review_rex.lua). review-open starts Neovim with REVIEW_AGENT_BLOCK, REVIEW_BRANCH
-- and REVIEW_BASE set; outside such a tab the branch's git config (branch.<name>.reviewAgent) supplies
-- the agent block.

local ok, agent_review = pcall(require, "agent_review")

-- The only codediff.setup() call in this configuration. The explorer shows a folder tree, and its
-- file and folder rows get agent-review's viewed mark. Keys that discard changes are off (a review must never drop the agent's work), the
-- explorer keys move off Space b (Buffers), and Tab / Shift-Tab browse the changed files.
require("codediff").setup({
  explorer = {
    width = 50, -- room for the review progress in the winbar
    view_mode = "tree", -- folders, not a flat list; i in the explorer toggles
    formatters = ok and require("agent_review.codediff").formatters() or nil,
  },
  keymaps = {
    view = {
      toggle_explorer = "<leader>n", -- the file tree key (navigation.lua), here for the diff's own tree
      focus_explorer = "<leader>e",
      discard_hunk = false,
      -- Only in codediff tabs; replaces ]f / [f. Tab elsewhere is unchanged (Ctrl-I jumps forward).
      next_file = "<Tab>",
      prev_file = "<S-Tab>",
    },
    explorer = { restore = false },
  },
})

-- Wrap long lines in the diff panes. codediff has no option for this: it turns wrap off when it renders
-- and each time a pane is entered, so turn it back on after its handlers ran. Side by side, a changed
-- line that wraps to a different height shifts the rows below it until the next scroll. Merge conflict
-- views keep codediff's setting.
local function wrap_diff_panes(tabpage)
  local view = vim.api.nvim_tabpage_is_valid(tabpage) and require("codediff").get_session(tabpage)
  if not view or view.result then
    return
  end
  for _, win in pairs({ view.original.winid, view.modified.winid }) do
    if vim.api.nvim_win_is_valid(win) and not vim.wo[win].wrap then
      vim.wo[win][0].wrap = true
    end
  end
end

local wrap_group = vim.api.nvim_create_augroup("diff_wrap", { clear = true })
vim.api.nvim_create_autocmd("User", {
  group = wrap_group,
  pattern = { "CodeDiffOpen", "CodeDiffRender" },
  callback = function(event)
    local tabpage = event.data.tabpage
    vim.schedule(function()
      wrap_diff_panes(tabpage)
    end)
  end,
})
vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter", "WinEnter", "FileType" }, {
  group = wrap_group,
  callback = function()
    local tabpage = vim.api.nvim_get_current_tabpage()
    vim.schedule(function()
      wrap_diff_panes(tabpage)
    end)
  end,
})

if not ok then
  vim.notify("review: agent-review.nvim is not installed (packages.lua; needs SSH access to GitHub)", vim.log.levels.WARN)
  return
end

local rex = require("config.review_rex")

agent_review.setup({
  -- Review JSON written by the pre-plugin review.lua; migrated per worktree and branch on first use.
  legacy_state_dir = vim.fn.stdpath("state") .. "/review",
  branch = function(root)
    return vim.env.REVIEW_BRANCH or require("agent_review.git").branch(root)
  end,
  base = function()
    return vim.env.REVIEW_BASE or require("agent_review.codediff").base()
  end,
  on_send = rex.on_send,
  on_approve = function(approval)
    local delivered, message = rex.on_approve(approval)
    if delivered == true then
      vim.schedule(function()
        vim.cmd("qall")
      end)
    end
    return delivered, message
  end,
})

local group = vim.api.nvim_create_augroup("review_rex", { clear = true })

-- codediff opens each diff in a new tab page. Close tab pages that hold only an empty, unnamed,
-- unchanged buffer, such as the one Neovim starts with under `nvim -c "CodeDiff ..."`, and wipe that
-- buffer so the buffer line does not list it.
local function is_empty_tab(tabpage)
  local wins = vim.api.nvim_tabpage_list_wins(tabpage)
  if #wins ~= 1 then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(wins[1])
  return vim.api.nvim_buf_get_name(buf) == ""
    and vim.bo[buf].buftype == ""
    and not vim.bo[buf].modified
    and vim.api.nvim_buf_line_count(buf) == 1
    and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

vim.api.nvim_create_autocmd("User", {
  group = group,
  pattern = "CodeDiffOpen",
  callback = function(event)
    local diff_tab = event.data and event.data.tabpage
    vim.schedule(function()
      for _, tabpage in ipairs(vim.api.nvim_list_tabpages()) do
        if tabpage ~= diff_tab and #vim.api.nvim_list_tabpages() > 1 and is_empty_tab(tabpage) then
          local buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_list_wins(tabpage)[1])
          vim.cmd(vim.api.nvim_tabpage_get_number(tabpage) .. "tabclose")
          if vim.api.nvim_buf_is_valid(buf) and #vim.fn.win_findbuf(buf) == 0 then
            vim.api.nvim_buf_delete(buf, {})
          end
        end
      end
    end)
  end,
})

-- report_status(state, msg): report a program status to Rex (OSC 7501), which shows it on the tab and,
-- when Rex is in the background, as a notification. state "clear" removes it.
local function report_status(state, msg)
  local fields = "state=" .. state
  if state ~= "clear" then
    fields = fields .. ":app=review"
  end
  if state == "blocked" then
    fields = fields .. ":kind=question"
  end
  if msg then
    fields = fields .. ":msg=" .. vim.base64.encode(msg)
  end
  vim.api.nvim_ui_send("\27]7501;" .. fields .. "\27\\")
end

-- In a tab opened by review-open: ask for attention until the user first focuses the tab.
if vim.env.REVIEW_AGENT_BLOCK then
  vim.api.nvim_create_autocmd("UIEnter", {
    group = group,
    once = true,
    callback = function()
      report_status("blocked", "Review ready: " .. (vim.env.REVIEW_BRANCH or "agent branch"))
      vim.api.nvim_create_autocmd("FocusGained", {
        group = group,
        once = true,
        callback = function()
          report_status("clear")
        end,
      })
    end,
  })
end

-- review-open starts Neovim before the Rex tab has its final size; the diff keeps the first split widths.
vim.api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    if require("agent_review.codediff").current_view() then
      vim.cmd("wincmd =")
    end
  end,
})

local map = vim.keymap.set
map("n", "<leader>rc", "<cmd>ReviewComment<cr>", { desc = "Review: comment on line" })
map("x", "<leader>rc", ":ReviewComment<cr>", { desc = "Review: comment on range" })
map("n", "<leader>re", "<cmd>ReviewEdit<cr>", { desc = "Review: edit draft comment" })
map("n", "<leader>rd", "<cmd>ReviewDelete<cr>", { desc = "Review: delete draft comment" })
map("n", "<leader>rl", "<cmd>ReviewList<cr>", { desc = "Review: list comments" })
map("n", "<leader>rg", "<cmd>ReviewGoto<cr>", { desc = "Review: go to comment" })
map("n", "<leader>rs", "<cmd>ReviewSend<cr>", { desc = "Review: send comments to agent" })
map("n", "<leader>rx", "<cmd>ReviewExport<cr>", { desc = "Review: export comments to Markdown" })
map("n", "<leader>ri", "<cmd>ReviewSinceLast<cr>", { desc = "Review: changes since last round" })
map("n", "<leader>rf", "<cmd>ReviewFull<cr>", { desc = "Review: full review" })
map("n", "<leader>rv", "<cmd>ReviewViewed<cr>", { desc = "Review: toggle file viewed" })
map("n", "<leader>ru", "<cmd>ReviewNextUnviewed<cr>", { desc = "Review: next unviewed file" })
map("n", "<leader>rr", "<cmd>ReviewResolve<cr>", { desc = "Review: resolve thread" })
map("n", "<leader>ro", "<cmd>ReviewReopen<cr>", { desc = "Review: reopen thread" })
map("n", "<leader>rt", "<cmd>ReviewChat<cr>", { desc = "Review: chat (comments and agent replies)" })
