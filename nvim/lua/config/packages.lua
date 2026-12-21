local github = function(repository)
  return "https://github.com/" .. repository
end

vim.pack.add({
  github("projekt0n/github-nvim-theme"),
  github("nvim-lua/plenary.nvim"),
  github("nvim-telescope/telescope.nvim"),
  github("kdheepak/lazygit.nvim"),
  github("nvim-tree/nvim-web-devicons"),
  github("akinsho/bufferline.nvim"),
  github("nvim-tree/nvim-tree.lua"),
  github("mason-org/mason.nvim"),
  github("mason-org/mason-lspconfig.nvim"),
  github("neovim/nvim-lspconfig"),
  github("nvim-treesitter/nvim-treesitter"),
  github("iamcco/markdown-preview.nvim"),
  github("sindrets/diffview.nvim"),
}, { confirm = false })

-- agent-review.nvim is not published yet: load it from its local checkout. When it is, add it to the
-- list above instead.
local agent_review = vim.fn.expand("~/git/github.com/fwiedmann/agent-review.nvim")
if vim.uv.fs_stat(agent_review) then
  vim.opt.runtimepath:append(agent_review)
end

vim.g.mkdp_filetypes = { "markdown" }
vim.cmd.packadd("markdown-preview.nvim")

require("bufferline").setup({})
