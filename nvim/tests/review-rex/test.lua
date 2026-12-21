-- Run by run.sh inside Neovim with the dotfiles config, a fake rex on PATH and REVIEW_* set.
local results, log = {}, vim.env.FAKE_REX_LOG
local function check(name, cond, detail) table.insert(results, (cond and "ok   " or "FAIL ") .. name .. (cond and "" or (" :: " .. vim.inspect(detail)))); vim.fn.writefile(results, vim.env.RESULTS) end
local function rexlog() return vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {} end
local function out() vim.fn.writefile(results, vim.env.RESULTS) end
local msgs = {}; local notify = vim.notify; vim.notify = function(m, l) table.insert(msgs, m) end
local store = require("agent_review.store")
check("plugin loaded", vim.fn.exists(":ReviewExport") == 2)
check("Space rx mapped", vim.fn.maparg(" rx", "n"):match("ReviewExport") ~= nil, vim.fn.maparg(" rx", "n"))
check("Visual Space rc mapped", vim.fn.maparg(" rc", "x"):match("ReviewComment") ~= nil)
check("ReviewApprove not mapped", vim.fn.maparg(" ra", "n") == "")
vim.cmd("CodeDiff main")
vim.wait(5000, function()
  local v = require("codediff").get_session()
  local m = v and v.modified
  return m ~= nil and m.path == "f.txt" and m.winid ~= nil and vim.api.nvim_win_is_valid(m.winid)
    and vim.api.nvim_win_get_buf(m.winid) == m.bufnr
end, 20)
vim.wait(200)
check("the empty startup tab closed when the diff opened", vim.wait(2000, function()
  return #vim.api.nvim_list_tabpages() == 1
end, 20), #vim.api.nvim_list_tabpages())
local empty_listed = vim.tbl_filter(function(b)
  return vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) == "" and vim.bo[b].buftype == ""
end, vim.api.nvim_list_bufs())
check("its empty buffer is gone (the buffer line lists no [No Name])", #empty_listed == 0, empty_listed)
local session = store.session()
local data = store.load(session)
check("legacy JSON migrated (4 comments, round 2)", #data.comments == 4 and data.round == 2, { #data.comments, data.round })
check("legacy draft #4 still a draft", data.comments[4].round == nil)
check("migration recorded source", data.migrated_from and data.migrated_from:match("__feature%.json$") ~= nil, data.migrated_from)
-- Comment on the branch side.
vim.api.nvim_set_current_win(require("codediff").get_session().modified.winid)
local added = require("agent_review").comment(2, 2, "why uppercase?")
check("comment #5 added on the branch side", added and added.id == 5, { added, msgs, vim.api.nvim_buf_get_name(0) })
-- Failed delivery: rex send fails, drafts kept.
vim.env.FAKE_REX_FAIL = "send"
check("failed send returns false", require("agent_review").send() == false)
check("drafts kept after failed send", store.load(session).round == 2)
vim.env.FAKE_REX_FAIL = nil
vim.fn.delete(log)
check("retry succeeds", require("agent_review").send() == true)
local lines = rexlog()
local expected = ("send -b block:fake Review round 3 for feature (%s): address the comments in %s/round-3.md; write the reply JSON to %s/replies/round-3.json"):format(session.root, session.dir, session.dir)
check("round message keeps the skill's prefix and format", lines[1] == expected, { lines[1], expected })
check("Enter pressed", lines[2] == "send-key -b block:fake enter", lines[2])
local md = table.concat(vim.fn.readfile(session.dir .. "/round-3.md"), "\n")
check("round 3 has the legacy draft #4 and new #5 only", md:find("## 4%.") and md:find("## 5%.") and not md:find("## 3%."), md)
-- Agent reply through the Rex flow: the agent writes the JSON named in the message; the tab imports it.
local reply_path = lines[1]:match("write the reply JSON to (.+)$")
vim.fn.mkdir(vim.fs.dirname(reply_path), "p")
vim.fn.writefile({ vim.json.encode({ version = 1, session = store.load(session).id, replies = {
  { id = "round3-comment5", comment = 5, round = 3, author = "agent", status = "answered", body = "B is intentional." } } }) }, reply_path)
require("agent_review").import_inbox(session)
local thread = store.load(session).comments[5].thread
check("reply from the agent's JSON imported", thread and #thread.replies == 1 and thread.resolved == nil, thread)
check("reply file moved to imported/", vim.fn.filereadable(reply_path) == 0 and #vim.fn.glob(session.dir .. "/replies/imported/*.json", false, true) == 1)
check("Space ri/rv/re/rr mapped", vim.fn.maparg(" ri", "n"):match("ReviewSinceLast") and vim.fn.maparg(" rv", "n"):match("ReviewViewed") and vim.fn.maparg(" re", "n"):match("ReviewEdit") and vim.fn.maparg(" rr", "n"):match("ReviewResolve") and true or false)
-- Uncertain: Enter fails -> reviewer asked; choose keep.
require("agent_review").comment(1, 1, "third round")
vim.env.FAKE_REX_FAIL = "send-key"
local asked; vim.ui.select = function(items, o, cb) asked = o.prompt; cb(items[1]) end
require("agent_review").send()
check("uncertain delivery asks with the export path", asked and asked:find("round-4.md", 1, true) ~= nil, asked)
check("uncertain + keep leaves drafts", store.load(session).round == 3)
vim.env.FAKE_REX_FAIL = nil
require("agent_review").delete(6)
-- Stale approval refused, no message to the agent.
vim.fn.system({ "sh", "-c", "printf 'e\\n' >> f.txt && git commit -qam more" })
vim.fn.delete(log)
check("stale approval refused", require("agent_review").approve() == false, msgs[#msgs])
check("stale approval sends nothing", #rexlog() == 0, rexlog())
-- Dirty worktree refused.
vim.cmd("ReviewRefresh")
vim.fn.writefile({ "x" }, "scratch.txt")
check("dirty approval refused", require("agent_review").approve() == false, msgs[#msgs])
check("dirty approval sends nothing", #rexlog() == 0)
os.remove("scratch.txt")
-- No agent block: send fails with a clear message, export still works.
local block = vim.env.REVIEW_AGENT_BLOCK; vim.env.REVIEW_AGENT_BLOCK = nil
require("agent_review").comment(3, 3, "no agent")
check("no agent: send refused", require("agent_review").send() == false and msgs[#msgs]:match("no agent block") ~= nil, msgs[#msgs])
check("no agent: export works", require("agent_review").export() ~= nil)
check("no agent: nothing typed", #rexlog() == 0)
require("agent_review").delete(7)
vim.env.REVIEW_AGENT_BLOCK = block
-- Approval with SHA; config quits Neovim afterwards.
local head = vim.trim(vim.fn.system({ "git", "rev-parse", "HEAD" }))
check("approval delivered", require("agent_review").approve() == true, msgs[#msgs])
check("approval message carries the SHA", rexlog()[1] == ("send -b block:fake Review approved for feature (%s) at %s"):format(session.root, head), rexlog()[1])
table.insert(results, "approved; waiting for the config's qall")
out()
