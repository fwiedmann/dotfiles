# Neovim configuration

Small Neovim 0.12 configuration built around native APIs and ten plugins.

## Requirements

- Neovim 0.12.5
- Git and ripgrep
- `tree-sitter-cli` 0.26.1 or newer
- A Nerd Font selected in the terminal, for file icons
- Java, Go, and Node.js for the configured language servers

Mason installs the Java, Go, TypeScript/JavaScript, Terraform, TFLint, ESLint,
and Lua language servers.

## Layout

- `init.lua`: load order
- `lua/config/options.lua`: editor defaults
- `lua/config/packages.lua`: native `vim.pack` plugin list
- `lua/config/theme.lua`: GitHub Dark Default (matches Rex Merino Dark)
- `lua/config/keymaps.lua`: general keymaps
- `lua/config/autocmds.lua`: built-in editor automation
- `lua/config/navigation.lua`: nvim-tree, Telescope, and file icons
- `lua/config/treesitter.lua`: parser list and highlighting
- `lua/config/lsp.lua`: Mason, LSP, completion, and formatting
- `lua/config/review.lua`: diffview and review comments sent to an agent's Rex pane (see the top-level README)
- `markdown-preview.nvim`: Markdown preview in a browser

## Keymaps

| Key | Action |
| --- | --- |
| `<leader>n` | Toggle file tree |
| `<leader>ff` | Find files |
| `<leader>fg` | Search text |
| `<leader>fb` | Find buffers |
| `<S-h>` / `<S-l>` | Previous / next buffer |
| `<leader>bp` | Pick a buffer from the buffer line |
| `<leader>bc` | Close the current buffer |
| `gd` | Go to definition |
| `gr` | Find references |
| `gI` | Go to implementation |
| `gy` | Go to type definition |
| `gD` | TypeScript/JavaScript: go to source definition (skips `.d.ts`) |
| `K` | Show hover information (press again to enter the window) |
| `<C-s>` (insert) | Show signature help (also opens on `(` and `,`) |
| `<leader>la` | Code action |
| `<leader>ld` | Line diagnostics |
| `<leader>lf` | Format buffer |
| `<leader>lr` | Rename symbol |
| `<leader>rc` | Review: comment on line or visual range |
| `<leader>rd` | Review: delete the unsent comment on this line |
| `<leader>rl` | Review: list comments in quickfix |
| `<leader>rs` | Review: send unsent comments to the agent |

The leader key is Space. Native LSP completion confirms the selected item with
`Ctrl-Y` and shows the item's documentation in a popup next to the menu.

## Maintenance

- Review and update plugins with `:packupdate`, then write the review buffer.
- Update Treesitter parsers with `:TSUpdate`.
- Inspect or change language-server packages with `:Mason`.
- Check the setup with `:checkhealth vim.lsp mason nvim-treesitter`.

To add a plugin, add its repository to `packages.lua`. To remove one, remove
its entry, restart, then run `:packdel <name>`.

To add or remove a language, update both the parser list in `treesitter.lua`
and the server list in `lsp.lua`. Add a preferred formatter there only when
that language should format on save.
