-- agent-review.nvim callbacks that deliver review rounds and approvals to an agent's Rex pane.
-- The review-gate skill (agent-skills/skills/review-gate) reads these message prefixes; change both together.
--
-- The agent's Rex block comes from REVIEW_AGENT_BLOCK (set by bin/review-open) or the branch's git
-- config branch.<name>.reviewAgent.

local M = {}

---Runs a command and returns the vim.system result. Tests replace it with a fake transport.
---@type fun(args: string[]): vim.SystemCompleted
M.run = function(args)
  return vim.system(args, { text = true }):wait()
end

function M.agent_block(root, branch)
  if vim.env.REVIEW_AGENT_BLOCK and vim.env.REVIEW_AGENT_BLOCK ~= "" then
    return vim.env.REVIEW_AGENT_BLOCK
  end
  local result = M.run({ "git", "-C", root, "config", "branch." .. branch .. ".reviewAgent" })
  local block = result.code == 0 and vim.trim(result.stdout or "") or ""
  return block ~= "" and block or nil
end

---Type one line into the agent's pane and press Enter.
---@return boolean? delivered true, false (nothing typed) or nil (typed, not submitted)
---@return string? message
local function to_agent(root, branch, message)
  local agent = M.agent_block(root, branch)
  if not agent then
    return false, "no agent block (REVIEW_AGENT_BLOCK or branch." .. branch .. ".reviewAgent)"
  end
  local typed = M.run({ "rex", "send", "-b", agent, message })
  if typed.code ~= 0 then
    return false, vim.trim(typed.stderr or "rex send failed")
  end
  local entered = M.run({ "rex", "send-key", "-b", agent, "enter" })
  if entered.code ~= 0 then
    return nil, "typed the message into " .. agent .. " but Enter failed: " .. vim.trim(entered.stderr or "")
  end
  return true
end

---The round message. The skill matches its prefix "Review round N for <branch> (<worktree>): address the
---comments in <file>"; the reply path follows, and the agent's JSON there is imported by the plugin.
---@param round agent_review.Round
function M.round_message(round)
  return ("Review round %d for %s (%s): address the comments in %s; write the reply JSON to %s"):format(
    round.number,
    round.branch,
    round.root,
    round.markdown_path,
    round.reply_path
  )
end

---@param round agent_review.Round
function M.on_send(round)
  return to_agent(round.root, round.branch, M.round_message(round))
end

---@param approval agent_review.Approval
function M.on_approve(approval)
  return to_agent(
    approval.root,
    approval.branch,
    ("Review approved for %s (%s) at %s"):format(approval.branch, approval.root, approval.head)
  )
end

return M
