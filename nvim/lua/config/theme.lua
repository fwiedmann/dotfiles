-- Matches Rex's Merino Dark theme, which uses the GitHub Dark Default palette.
vim.opt.background = "dark"
vim.cmd.colorscheme("github_dark_default")
vim.api.nvim_set_hl(0, "Cursor", { fg = "#eff8ff", bg = "#2f81f7" })
vim.opt.guicursor = "n-v-c:block-Cursor,i:ver25-Cursor,r:hor20-Cursor"
