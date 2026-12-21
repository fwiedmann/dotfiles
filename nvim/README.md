# Neovim configuration

Small Neovim 0.12 configuration built around native APIs and a few plugins.

## Requirements

- Neovim 0.12.5
- Git and ripgrep
- SSH access to the private `fwiedmann/agent-review.nvim` repository, which `vim.pack` clones on first start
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
- `lua/config/review.lua`: diffview and agent-review.nvim setup, review keymaps and Rex tab status (see the top-level README)
- `lua/config/review_rex.lua`: delivers review rounds and approvals to the agent's Rex pane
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
| `<leader>rc` | Review: comment on line or visual range (opens a floating Markdown editor: `:w` saves, `q` cancels, `gs` inserts a suggestion) |
| `<leader>rd` | Review: delete the draft comment on this line |
| `<leader>rl` | Review: list comments in quickfix |
| `<leader>re` | Review: edit the draft comment on this line (floating editor) |
| `<leader>rg` | Review: jump to a comment on its side of the diff |
| `<leader>rs` | Review: send draft comments to the agent |
| `<leader>rx` | Review: export draft comments to Markdown (nothing is sent) |
| `<leader>ri` / `<leader>rf` | Review: changes since the last round / full review |
| `<leader>rv` / `<leader>ru` | Review: toggle file viewed / next unviewed file |
| `<leader>rr` / `<leader>ro` | Review: resolve / reopen the thread on this line |
| `:ReviewApprove` | Review: approve the reviewed commit (command only, no mapping) |

The leader key is Space. Native LSP completion confirms the selected item with
`Ctrl-Y` and shows the item's documentation in a popup next to the menu.

## Tests

`tests/review-rex/run.sh [agent-review.nvim checkout]` (default: the copy `vim.pack` installed) runs the review setup headless against a
fake `rex` in a disposable repository: legacy state migration, failed, uncertain and successful
sends, the round message format, reply import, stale and dirty approval refusal, the approval
message with its SHA, and the automatic quit. Nothing reaches Rex or a real branch.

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
