-- Run by run.sh inside Neovim with this config. Checks the which-key and navigation keys, using
-- in-process fake language servers with chosen capabilities.
local results = {}
local function check(name, ok, detail)
  table.insert(results, (ok and "ok   " or "FAIL ") .. name .. (ok and "" or (" :: " .. vim.inspect(detail))))
end
local function buf_map(buf, mode, lhs)
  for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, mode)) do
    if m.lhs == lhs:gsub("<leader>", " ") then
      return m
    end
  end
end
local function global_map(mode, lhs)
  local m = vim.fn.maparg(lhs, mode, false, true)
  return (m.lhs and m.buffer == 0) and m or nil
end

-- A fake server: answers initialize with the given capabilities and nothing else.
local function fake_server(name, capabilities)
  return function()
    return {
      request = function(method, _, callback)
        if method == "initialize" then
          callback(nil, { capabilities = capabilities })
        else
          callback(nil, nil)
        end
        return true, 1
      end,
      notify = function() return true end,
      is_closing = function() return false end,
      terminate = function() end,
    }
  end
end

-- Global keys
for _, k in ipairs({ "<leader>?", "<leader>k", "<leader>fh", "<leader>fd", "<leader>ff", "<leader>fg", "<leader>fb", "<leader>lg" }) do
  local m = global_map("n", k)
  check(k .. " mapped with a description", m and m.desc and m.desc ~= "", m)
end
check("Space fh is Telescope help tags", (global_map("n", "<leader>fh") or {}).desc:find("help") ~= nil)
check("Space ? searches keymaps", (global_map("n", "<leader>?") or {}).desc:find("keymaps") ~= nil)
check("Visual Space rc kept", global_map("x", "<leader>rc") ~= nil)
for _, k in ipairs({ "rc", "rd", "rl", "rs", "rx", "ri", "rf", "rv", "ru", "re", "rr", "ro", "rt" }) do
  check("Space " .. k .. " mapped", global_map("n", "<leader>" .. k) ~= nil)
end
check("ReviewApprove has no key", not vim.fn.execute("nmap"):find("ReviewApprove"))

-- Native LSP defaults are not global any more (they would show, and fail, without a server)
for _, k in ipairs({ "grr", "grn", "gri", "grt", "gO" }) do
  check("no global " .. k, global_map("n", k) == nil)
end
check("no global gra", global_map("n", "gra") == nil and global_map("x", "gra") == nil)

-- A buffer without a language server
vim.cmd("enew")
local plain = vim.api.nvim_get_current_buf()
check("plain buffer: no gd/gr/grr/K mapping", not (buf_map(plain, "n", "gd") or buf_map(plain, "n", "gr") or buf_map(plain, "n", "grr") or buf_map(plain, "n", "K")))

-- One server with definition, references, hover, symbols; a second with implementation and references
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.cmd("edit " .. dir .. "/main.txt") -- no real server attaches to text
local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "const a = 1", "a" })
vim.lsp.start({
  name = "fake_a",
  cmd = fake_server("fake_a", {
    definitionProvider = true,
    referencesProvider = true,
    hoverProvider = true,
    documentSymbolProvider = true,
    workspaceSymbolProvider = true,
    renameProvider = true,
  }),
  root_dir = dir,
}, { bufnr = buf })
vim.wait(2000, function() return #vim.lsp.get_clients({ bufnr = buf }) == 1 end)
vim.wait(100)
check("gd mapped", buf_map(buf, "n", "gd") ~= nil)
check("K is hover", (buf_map(buf, "n", "K") or {}).desc == "Hover documentation")
check("grr is Find usages / references", (buf_map(buf, "n", "grr") or {}).desc == "Find usages / references")
check("Space fu is Find usages / references", (buf_map(buf, "n", "<leader>fu") or {}).desc == "Find usages / references")
check("Space fs, Space fS mapped", buf_map(buf, "n", "<leader>fs") ~= nil and buf_map(buf, "n", "<leader>fS") ~= nil)
check("grn and Space lr mapped (rename)", buf_map(buf, "n", "grn") ~= nil and buf_map(buf, "n", "<leader>lr") ~= nil)
check("no plain gr mapping (gr stays a prefix)", buf_map(buf, "n", "gr") == nil)
check("no nowait on gr*", not vim.iter(vim.api.nvim_buf_get_keymap(buf, "n")):any(function(m) return m.lhs:sub(1, 2) == "gr" and m.nowait == 1 end))
check("unsupported: no gI / gri / Space li / gra", not (buf_map(buf, "n", "gI") or buf_map(buf, "n", "gri") or buf_map(buf, "n", "<leader>li") or buf_map(buf, "n", "gra")))
check("gD only for ts_ls", buf_map(buf, "n", "gD") == nil)

local refs_before = vim.fn.maparg("grr", "n", false, true).callback
vim.lsp.start({
  name = "fake_b",
  cmd = fake_server("fake_b", { implementationProvider = true, referencesProvider = true, callHierarchyProvider = true }),
  root_dir = dir,
}, { bufnr = buf })
vim.wait(2000, function() return #vim.lsp.get_clients({ bufnr = buf }) == 2 end)
vim.wait(100)
check("second server adds gI and gri", buf_map(buf, "n", "gI") ~= nil and buf_map(buf, "n", "gri") ~= nil)
check("second server adds Space li / lo", buf_map(buf, "n", "<leader>li") ~= nil and buf_map(buf, "n", "<leader>lo") ~= nil)
check("grr not registered twice", vim.fn.maparg("grr", "n", false, true).callback == refs_before)
local count = 0
for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
  if m.desc == "Find usages / references" then count = count + 1 end
end
check("one grr and one Space fu", count == 2, count)

-- Typing the keys runs the action
local called = {}
local tb = require("telescope.builtin")
tb.lsp_references = function(opts) called.refs = opts end
tb.lsp_incoming_calls = function() called.incoming = true end
vim.api.nvim_feedkeys(vim.keycode("grr"), "xt", false)
check("typing grr opens references without the declaration", called.refs and called.refs.include_declaration == false, called)
called.refs = nil
vim.api.nvim_feedkeys(vim.keycode("<Space>fu"), "xt", false)
check("typing Space fu opens references", called.refs ~= nil, called)
vim.api.nvim_feedkeys(vim.keycode("<Space>li"), "xt", false)
check("typing Space li opens incoming calls", called.incoming == true, called)

-- codediff: g? is codediff's help, the historical side gets no LSP keys
local repo = vim.fn.tempname()
vim.fn.mkdir(repo, "p")
vim.system({ "sh", "-c", "cd " .. repo .. " && git init -q -b main && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m base && printf 'a\\n' > f.lua && git add f.lua && git -c user.email=t@t -c user.name=t commit -qm one && printf 'b\\n' > f.lua" }):wait()
vim.cmd("cd " .. repo)
vim.cmd("CodeDiff -C " .. repo .. " HEAD") -- f.lua is modified against HEAD
vim.wait(5000, function()
  local v = require("codediff").get_session()
  return v and v.modified.path == "f.lua" and v.original.bufnr and vim.api.nvim_buf_is_valid(v.original.bufnr)
end, 20)
vim.wait(300)
local view = require("codediff").get_session()
check("codediff explorer has its keys (R refresh)", view and buf_map(view.explorer.bufnr, "n", "R") ~= nil)
for side, pane in pairs({ old = view.original, new = view.modified }) do
  check("diff " .. side .. " side has codediff's g? help", buf_map(pane.bufnr, "n", "g?") ~= nil)
end
local b = view.original.bufnr
check("historical side is a codediff:/// buffer", vim.api.nvim_buf_get_name(b):match("^codediff://") ~= nil, vim.api.nvim_buf_get_name(b))
check("historical side: no LSP keys", not (buf_map(b, "n", "gd") or buf_map(b, "n", "grr")) and #vim.lsp.get_clients({ bufnr = b }) == 0)
check("discard keys are off in the diff", buf_map(view.modified.bufnr, "n", "<leader>hr") == nil)
check("explorer restore (X) is off", buf_map(view.explorer.bufnr, "n", "X") == nil)
for name, buf in pairs({ explorer = view.explorer.bufnr, old = view.original.bufnr, new = view.modified.bufnr }) do
  local next_map, prev_map = buf_map(buf, "n", "<Tab>"), buf_map(buf, "n", "<S-Tab>")
  check("Tab / Shift-Tab browse files in the " .. name .. " buffer",
    next_map and next_map.desc == "Next file" and prev_map and prev_map.desc == "Previous file")
end
check("]f is free again in the diff", buf_map(view.modified.bufnr, "n", "]f") == nil)
check("Tab is not mapped outside the diff (no global mapping)", #vim.tbl_filter(function(m)
  return m.lhs == "<Tab>" or m.lhs == "<S-Tab>"
end, vim.api.nvim_get_keymap("n")) == 0)
check("Space b stays Buffers in the diff", buf_map(view.modified.bufnr, "n", "<leader>b") == nil)

-- the explorer has room for the review progress
check("explorer shows the folder tree", require("codediff.config").options.explorer.view_mode == "tree")
check("explorer is 50 columns wide", vim.api.nvim_win_get_width(view.explorer.winid) == 50, vim.api.nvim_win_get_width(view.explorer.winid))

-- Space n toggles codediff's sidebar, not nvim-tree
local function type_keys(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
  vim.wait(300)
end
local function sidebar_open()
  return #vim.fn.win_findbuf(view.explorer.bufnr) > 0
end
local function tree_open()
  return require("nvim-tree.api").tree.is_visible()
end
vim.api.nvim_set_current_win(view.modified.winid)
type_keys("<Space>n")
check("Space n hides the sidebar", not sidebar_open() and not tree_open())
type_keys("<Space>n")
check("Space n shows the sidebar again", sidebar_open() and not tree_open())
type_keys("<Space>e")
check("Space e focuses the sidebar", vim.api.nvim_get_current_buf() == view.explorer.bufnr)
type_keys("<Space>n")
check("Space n hides the sidebar from inside it", not sidebar_open())
type_keys("<Space>n")

-- wrap survives entering panes, re-rendering and the layout toggle
local function wrapped()
  local v = require("codediff").get_session()
  for _, win in pairs({ v.original.winid, v.modified.winid }) do
    if vim.api.nvim_win_is_valid(win) and not vim.wo[win].wrap then
      return false
    end
  end
  return true
end
check("side by side wraps", wrapped())
for _, side in ipairs({ "original", "modified" }) do
  vim.api.nvim_set_current_win(require("codediff").get_session()[side].winid)
  vim.wait(100)
  check("still wraps after entering the " .. side .. " pane", wrapped())
end
type_keys("t")
vim.wait(500)
check("inline layout wraps", require("codediff").get_session().layout == "inline" and wrapped())
type_keys("t")
vim.wait(500)
check("side by side wraps after toggling back", require("codediff").get_session().layout == "side-by-side" and wrapped())
local explorer_win = vim.fn.win_findbuf(view.explorer.bufnr)[1]
check("the sidebar itself does not wrap", explorer_win and not vim.wo[explorer_win].wrap)

vim.fn.writefile(results, vim.env.RESULTS)
vim.cmd("qa!")
