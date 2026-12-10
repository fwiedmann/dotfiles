-- Review an agent's worktree branch in diffview and send line comments back to the agent's Rex pane.
-- review-open starts Neovim with REVIEW_AGENT_BLOCK, REVIEW_BRANCH and REVIEW_BASE set; outside such a
-- tab the branch's git config (branch.<name>.reviewAgent) supplies the agent block.

local M = {}

local ns = vim.api.nvim_create_namespace("review")
local state_dir = vim.fn.stdpath("state") .. "/review"

vim.api.nvim_set_hl(0, "ReviewComment", { default = true, link = "DiagnosticVirtualTextInfo" })
vim.api.nvim_set_hl(0, "ReviewCommentSent", { default = true, link = "Comment" })

local function git(args)
  local result = vim.system(vim.list_extend({ "git" }, args), { text = true }):wait()
  if result.code ~= 0 then
    return nil
  end
  return vim.trim(result.stdout)
end

local function repo_root()
  return git({ "rev-parse", "--show-toplevel" })
end

local function current_branch()
  return vim.env.REVIEW_BRANCH or git({ "symbolic-ref", "--quiet", "--short", "HEAD" })
end

local function agent_block(branch)
  return vim.env.REVIEW_AGENT_BLOCK or git({ "config", "branch." .. branch .. ".reviewAgent" })
end

local function slug(text)
  return (text:gsub("[^%w%-_.]", "_"))
end

local function store_path(root, branch)
  return state_dir .. "/" .. slug(root) .. "__" .. slug(branch) .. ".json"
end

local function load(root, branch)
  local file = io.open(store_path(root, branch), "r")
  if not file then
    return { round = 0, next_id = 1, comments = {} }
  end
  local data = vim.json.decode(file:read("*a"))
  file:close()
  return data
end

local function save(root, branch, data)
  vim.fn.mkdir(state_dir, "p")
  local file = assert(io.open(store_path(root, branch), "w"))
  file:write(vim.json.encode(data))
  file:close()
end

-- location(bufnr): repo-relative path and side ("old" for the base revision, "new" for the working tree)
-- of a buffer, or nil when the buffer is not part of the review.
local function location(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local root = repo_root()
  if not root then
    return nil
  end
  if name:match("^diffview://") then
    local ok, lib = pcall(require, "diffview.lib")
    local view = ok and lib.get_current_view()
    local entry = view and view:infer_cur_file()
    if not entry then
      return nil
    end
    return entry.path, "old"
  end
  local real = vim.uv.fs_realpath(name)
  local real_root = vim.uv.fs_realpath(root)
  if not real or not real_root or real:sub(1, #real_root + 1) ~= real_root .. "/" then
    return nil
  end
  return real:sub(#real_root + 2), "new"
end

function M.render(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  local root, branch = repo_root(), current_branch()
  local path, side = location(bufnr)
  if not (root and branch and path) then
    return
  end
  local line_count = vim.api.nvim_buf_line_count(bufnr)
  for _, comment in ipairs(load(root, branch).comments) do
    if comment.path == path and comment.side == side and comment.line_end <= line_count then
      local hl = comment.round and "ReviewCommentSent" or "ReviewComment"
      local prefix = comment.round and ("  ✓ #%d (round %d) "):format(comment.id, comment.round)
        or ("  ✎ #%d "):format(comment.id)
      local virt_lines = {}
      for index, text in ipairs(vim.split(comment.body, "\n")) do
        virt_lines[#virt_lines + 1] = { { (index == 1 and prefix or "     ") .. text, hl } }
      end
      vim.api.nvim_buf_set_extmark(bufnr, ns, comment.line_end - 1, 0, { virt_lines = virt_lines })
    end
  end
end

local function render_visible()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    M.render(vim.api.nvim_win_get_buf(win))
  end
end

function M.comment(line_start, line_end)
  local bufnr = vim.api.nvim_get_current_buf()
  local root, branch = repo_root(), current_branch()
  local path, side = location(bufnr)
  if not (root and branch and path) then
    vim.notify("review: this buffer is not a file of the reviewed branch", vim.log.levels.WARN)
    return
  end
  vim.ui.input({ prompt = ("Comment %s:%d-%d: "):format(path, line_start, line_end) }, function(body)
    if not body or body == "" then
      return
    end
    local data = load(root, branch)
    table.insert(data.comments, {
      id = data.next_id,
      path = path,
      side = side,
      line_start = line_start,
      line_end = line_end,
      code = vim.api.nvim_buf_get_lines(bufnr, line_start - 1, line_end, false),
      body = body,
    })
    data.next_id = data.next_id + 1
    save(root, branch, data)
    render_visible()
  end)
end

function M.delete()
  local root, branch = repo_root(), current_branch()
  local path, side = location(0)
  if not (root and branch and path) then
    return
  end
  local line = vim.api.nvim_win_get_cursor(0)[1]
  local data = load(root, branch)
  for index, comment in ipairs(data.comments) do
    local here = comment.path == path and comment.side == side
      and line >= comment.line_start and line <= comment.line_end
    if here and not comment.round then
      table.remove(data.comments, index)
      save(root, branch, data)
      render_visible()
      return
    end
  end
  vim.notify("review: no unsent comment on this line", vim.log.levels.INFO)
end

function M.list()
  local root, branch = repo_root(), current_branch()
  if not (root and branch) then
    return
  end
  local items = {}
  for _, comment in ipairs(load(root, branch).comments) do
    items[#items + 1] = {
      filename = root .. "/" .. comment.path,
      lnum = comment.line_start,
      text = ("#%d %s%s: %s"):format(
        comment.id,
        comment.side == "old" and "[base] " or "",
        comment.round and ("[round " .. comment.round .. "]") or "[unsent]",
        comment.body
      ),
    }
  end
  vim.fn.setqflist({}, " ", { title = "Review comments: " .. branch, items = items })
  vim.cmd("copen")
end

-- to_agent(agent, message): type a one-line message into the agent's Rex pane and press Enter.
local function to_agent(agent, message)
  local typed = vim.system({ "rex", "send", "-b", agent, message }, { text = true }):wait()
  if typed.code ~= 0 then
    return false, typed.stderr
  end
  local entered = vim.system({ "rex", "send-key", "-b", agent, "enter" }, { text = true }):wait()
  return entered.code == 0, entered.stderr
end

local function markdown(branch, round, comments)
  local lines = {
    ("# Review round %d for %s"):format(round, branch),
    "",
    "Address every comment. Lines marked [base] refer to the base revision, the rest to the branch.",
  }
  for _, comment in ipairs(comments) do
    local range = comment.line_start == comment.line_end and tostring(comment.line_start)
      or (comment.line_start .. "-" .. comment.line_end)
    vim.list_extend(lines, {
      "",
      ("## %d. `%s:%s`%s"):format(comment.id, comment.path, range, comment.side == "old" and " [base]" or ""),
      "",
      "```",
    })
    vim.list_extend(lines, comment.code)
    vim.list_extend(lines, { "```", "", comment.body })
  end
  return lines
end

function M.send()
  local root, branch = repo_root(), current_branch()
  local agent = branch and agent_block(branch)
  if not (root and branch and agent) then
    vim.notify("review: no agent block (REVIEW_AGENT_BLOCK or branch.<name>.reviewAgent)", vim.log.levels.ERROR)
    return
  end
  local data = load(root, branch)
  local unsent = vim.tbl_filter(function(comment)
    return not comment.round
  end, data.comments)
  if #unsent == 0 then
    vim.notify("review: no unsent comments", vim.log.levels.INFO)
    return
  end
  local round = data.round + 1
  vim.fn.mkdir(state_dir, "p")
  local file = ("%s/%s-round-%d.md"):format(state_dir, slug(branch), round)
  vim.fn.writefile(markdown(branch, round, unsent), file)
  local ok, err = to_agent(agent, ("Review round %d for %s (%s): address the comments in %s"):format(round, branch, root, file))
  if not ok then
    vim.notify("review: sending to the agent failed: " .. (err or ""), vim.log.levels.ERROR)
    return
  end
  for _, comment in ipairs(unsent) do
    comment.round = round
  end
  data.round = round
  save(root, branch, data)
  render_visible()
  vim.notify(("review: sent round %d (%d comments)"):format(round, #unsent))
end

function M.approve(force)
  local root, branch = repo_root(), current_branch()
  local agent = branch and agent_block(branch)
  if not (root and branch and agent) then
    vim.notify("review: no agent block (REVIEW_AGENT_BLOCK or branch.<name>.reviewAgent)", vim.log.levels.ERROR)
    return
  end
  local data = load(root, branch)
  for _, comment in ipairs(data.comments) do
    if not comment.round and not force then
      vim.notify("review: unsent comments left; :ReviewSend them or :ReviewApprove! to drop them", vim.log.levels.WARN)
      return
    end
  end
  local ok, err = to_agent(agent, ("Review approved for %s (%s)"):format(branch, root))
  if not ok then
    vim.notify("review: sending to the agent failed: " .. (err or ""), vim.log.levels.ERROR)
    return
  end
  os.remove(store_path(root, branch))
  vim.cmd("qall")
end

require("diffview").setup({
  enhanced_diff_hl = true,
  hooks = {
    diff_buf_win_enter = function(bufnr)
      vim.schedule(function()
        M.render(bufnr)
      end)
    end,
  },
})

local group = vim.api.nvim_create_augroup("review", { clear = true })

vim.api.nvim_create_autocmd("BufWinEnter", {
  group = group,
  callback = function(event)
    M.render(event.buf)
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

-- review-open starts Neovim before the Rex tab has its final size; diffview keeps the first split widths.
vim.api.nvim_create_autocmd("VimResized", {
  group = group,
  callback = function()
    if require("diffview.lib").get_current_view() then
      vim.cmd("wincmd =")
    end
  end,
})

-- diffview refreshes its file list when the git index changes, but Neovim only rereads changed files
-- on focus. Poll so an agent's commits show up in an open review tab, even while it is in the background.
vim.uv.new_timer():start(
  1000,
  1000,
  vim.schedule_wrap(function()
    if require("diffview.lib").get_current_view() then
      vim.cmd("silent! checktime")
    end
  end)
)

-- A reload drops the comment marks; draw them again.
vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = group,
  callback = function(event)
    M.render(event.buf)
  end,
})

vim.api.nvim_create_user_command("ReviewComment", function(opts)
  M.comment(opts.line1, opts.line2)
end, { range = true, desc = "Comment on the current line or range" })
vim.api.nvim_create_user_command("ReviewDelete", M.delete, { desc = "Delete the unsent comment on this line" })
vim.api.nvim_create_user_command("ReviewList", M.list, { desc = "List review comments in quickfix" })
vim.api.nvim_create_user_command("ReviewSend", M.send, { desc = "Send unsent comments to the agent" })
vim.api.nvim_create_user_command("ReviewApprove", function(opts)
  M.approve(opts.bang)
end, { bang = true, desc = "Tell the agent the review is approved and quit" })

local map = vim.keymap.set
map("n", "<leader>rc", "<cmd>ReviewComment<cr>", { desc = "Review: comment on line" })
map("x", "<leader>rc", ":ReviewComment<cr>", { desc = "Review: comment on range" })
map("n", "<leader>rd", "<cmd>ReviewDelete<cr>", { desc = "Review: delete comment" })
map("n", "<leader>rl", "<cmd>ReviewList<cr>", { desc = "Review: list comments" })
map("n", "<leader>rs", "<cmd>ReviewSend<cr>", { desc = "Review: send comments to agent" })

return M
