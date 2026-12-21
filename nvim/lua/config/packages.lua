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
  github("esmuellert/codediff.nvim"), -- downloads its native diff library from its GitHub release
  github("folke/which-key.nvim"),
  -- Private repository: cloned over SSH. Switch to github("fwiedmann/agent-review.nvim") once it is public.
  "git@github.com:fwiedmann/agent-review.nvim",
}, { confirm = false })

vim.g.mkdp_filetypes = { "markdown" }
vim.cmd.packadd("markdown-preview.nvim")

require("bufferline").setup({})
