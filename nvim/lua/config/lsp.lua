require("mason").setup()

vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      diagnostics = {
        globals = { "vim" },
      },
      workspace = {
        library = vim.api.nvim_get_runtime_file("", true),
        checkThirdParty = false,
      },
    },
  },
})

require("mason-lspconfig").setup({
  ensure_installed = {
    "eslint",
    "gopls",
    "jdtls",
    "lua_ls",
    "terraformls",
    "tflint",
    "ts_ls",
  },
  automatic_enable = true,
})

local preferred_formatter = {
  go = "gopls",
  java = "jdtls",
  javascript = "ts_ls",
  javascriptreact = "ts_ls",
  lua = "lua_ls",
  terraform = "terraformls",
  typescript = "ts_ls",
  typescriptreact = "ts_ls",
}

local function format(buffer)
  local name = preferred_formatter[vim.bo[buffer].filetype]
  if not name then
    return
  end

  local clients = vim.lsp.get_clients({ bufnr = buffer, name = name })
  local client = clients[1]
  if client and client:supports_method("textDocument/formatting") then
    vim.lsp.buf.format({ bufnr = buffer, id = client.id, timeout_ms = 2000 })
  end
end

-- Show the selected completion item's documentation in a popup, and draw
-- borders around hover and signature-help windows.
vim.opt.completeopt = { "menuone", "noselect", "popup", "fuzzy" }
vim.o.winborder = "rounded"

local attach_group = vim.api.nvim_create_augroup("config.lsp.attach", { clear = true })
local format_group = vim.api.nvim_create_augroup("config.lsp.format", { clear = true })
local signature_group = vim.api.nvim_create_augroup("config.lsp.signature", { clear = true })

-- ts_ls jumps to .d.ts files on gd. This asks it for the implementation
-- source instead (TypeScript 4.7 or newer).
local function go_to_source_definition(client, buffer)
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:exec_cmd({
    title = "Go to source definition",
    command = "_typescript.goToSourceDefinition",
    arguments = { params.textDocument.uri, params.position },
  }, { bufnr = buffer }, function(err, result)
    if err or not result or vim.tbl_isempty(result) then
      vim.notify("No source definition found", vim.log.levels.INFO)
      return
    end
    vim.lsp.util.show_document(result[1], client.offset_encoding, { focus = true })
  end)
end

-- Neovim's default LSP keys (grn, gra, grr, gri, grt, grx, gO) are global, so they would show up,
-- and fail, in buffers without a language server, such as Diffview's historical revisions. They are
-- recreated per buffer below, for the methods the attached server supports.
for _, default in ipairs({
  { "n", "grn" },
  { { "n", "x" }, "gra" },
  { "n", "grr" },
  { "n", "gri" },
  { "n", "grt" },
  { "n", "grx" },
  { "n", "gO" },
}) do
  pcall(vim.keymap.del, default[1], default[2])
end

-- Telescope pickers, looked up when the key is pressed.
local function picker(name, opts)
  return function()
    require("telescope.builtin")[name](opts)
  end
end

---Language actions for an LSP-attached buffer. method: required server capability (nil: always);
---client: only for that server.
local function lsp_actions(buffer, client)
  return {
    { keys = { "gd" }, method = "textDocument/definition", desc = "Go to definition", run = vim.lsp.buf.definition },
    { keys = { "K" }, method = "textDocument/hover", desc = "Hover documentation", run = vim.lsp.buf.hover },
    {
      keys = { "gI", "gri" },
      method = "textDocument/implementation",
      desc = "Go to implementation",
      run = vim.lsp.buf.implementation,
    },
    {
      keys = { "gy", "grt" },
      method = "textDocument/typeDefinition",
      desc = "Go to type definition",
      run = vim.lsp.buf.type_definition,
    },
    {
      keys = { "gD" },
      client = "ts_ls",
      desc = "Go to source definition (skips .d.ts)",
      run = function()
        go_to_source_definition(client, buffer)
      end,
    },
    {
      keys = { "grr", "<leader>fu" },
      method = "textDocument/references",
      desc = "Find usages / references",
      run = picker("lsp_references", { include_declaration = false }),
    },
    {
      keys = { "<leader>fs" },
      method = "textDocument/documentSymbol",
      desc = "Find symbols in this file",
      run = picker("lsp_document_symbols"),
    },
    {
      keys = { "gO" },
      method = "textDocument/documentSymbol",
      desc = "Outline of this file (location list)",
      run = vim.lsp.buf.document_symbol,
    },
    {
      keys = { "<leader>fS" },
      method = "workspace/symbol",
      desc = "Find symbols in the workspace",
      run = picker("lsp_dynamic_workspace_symbols"),
    },
    {
      keys = { "<leader>li" },
      method = "textDocument/prepareCallHierarchy",
      desc = "Incoming calls (callers)",
      run = picker("lsp_incoming_calls"),
    },
    {
      keys = { "<leader>lo" },
      method = "textDocument/prepareCallHierarchy",
      desc = "Outgoing calls (callees)",
      run = picker("lsp_outgoing_calls"),
    },
    {
      keys = { "<leader>la", "gra" },
      mode = { "n", "x" },
      method = "textDocument/codeAction",
      desc = "Code action",
      run = vim.lsp.buf.code_action,
    },
    { keys = { "<leader>lr", "grn" }, method = "textDocument/rename", desc = "Rename symbol", run = vim.lsp.buf.rename },
    { keys = { "grx" }, method = "textDocument/codeLens", desc = "Run code lens", run = vim.lsp.codelens.run },
    { keys = { "<leader>ld" }, desc = "Line diagnostics", run = vim.diagnostic.open_float },
    {
      keys = { "<leader>lf" },
      method = "textDocument/formatting",
      desc = "Format buffer",
      run = function()
        format(buffer)
      end,
    },
  }
end

vim.api.nvim_create_autocmd("LspAttach", {
  group = attach_group,
  callback = function(event)
    local client = assert(vim.lsp.get_client_by_id(event.data.client_id))
    local buffer = event.buf

    if client:supports_method("textDocument/completion") then
      vim.lsp.completion.enable(true, client.id, buffer, { autotrigger = true })
    end

    if client:supports_method("textDocument/signatureHelp") then
      vim.api.nvim_clear_autocmds({ group = signature_group, buffer = buffer })
      vim.api.nvim_create_autocmd("InsertCharPre", {
        group = signature_group,
        buffer = buffer,
        callback = function()
          if vim.v.char == "(" or vim.v.char == "," then
            vim.schedule(vim.lsp.buf.signature_help)
          end
        end,
      })
    end

    -- Each action once, with all its keys. Registered only when this client supports the method,
    -- and only once per buffer and key when several servers attach.
    local mapped = vim.b[buffer].lsp_mapped_keys or {}
    for _, action in ipairs(lsp_actions(buffer, client)) do
      local supported = action.method == nil or client:supports_method(action.method)
      local only = action.client == nil or action.client == client.name
      if supported and only then
        for _, keys in ipairs(action.keys) do
          local mode = action.mode or "n"
          local id = (type(mode) == "table" and table.concat(mode) or mode) .. keys
          if not mapped[id] then
            vim.keymap.set(mode, keys, function()
              action.run()
            end, { buffer = buffer, desc = action.desc })
            mapped[id] = true
          end
        end
      end
    end
    vim.b[buffer].lsp_mapped_keys = mapped

    vim.api.nvim_clear_autocmds({ group = format_group, buffer = buffer })
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = format_group,
      buffer = buffer,
      callback = function()
        format(buffer)
      end,
    })
  end,
})
