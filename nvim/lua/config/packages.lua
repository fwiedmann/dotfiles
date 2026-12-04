local github = function(repository)
  return "https://github.com/" .. repository
end

vim.pack.add({
  github("dracula/vim"),
  github("projekt0n/github-nvim-theme"),
  github("f-person/auto-dark-mode.nvim"),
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
}, { confirm = false })

vim.g.mkdp_filetypes = { "markdown" }
vim.cmd.packadd("markdown-preview.nvim")

require("bufferline").setup({})
