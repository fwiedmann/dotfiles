-- which-key: pause after a prefix to see what follows. Actions are defined (with their desc) where
-- they live; this file only names the groups and adds the buffer-local view.
local which_key = require("which-key")

which_key.setup({
  preset = "modern",
  delay = 300,
  win = { border = "rounded" },
})

which_key.add({
  { "<leader>b", group = "Buffers" },
  { "<leader>f", group = "Find" },
  { "<leader>l", group = "Language" },
  { "<leader>r", group = "Review", mode = { "n", "x" } },
  { "gr", group = "Language server" },
  { "<leader>h", group = "Hunks (codediff)" },
})

vim.keymap.set("n", "<leader>k", function()
  which_key.show({ global = false })
end, { desc = "Keymaps of this buffer" })
