# Neovim configuration

Small Neovim 0.12 configuration built around native APIs and a few plugins.

## Requirements

- Neovim 0.12.5
- Git and ripgrep
- SSH access to the private `fwiedmann/agent-review.nvim` repository, which `vim.pack` clones on first start
- Network access on the first diff: codediff downloads its native diff library from its GitHub release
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
- `lua/config/which-key.lua`: which-key groups and `Space k`
- `lua/config/keymaps.lua`: general keymaps
- `lua/config/autocmds.lua`: built-in editor automation
- `lua/config/navigation.lua`: nvim-tree, Telescope, and file icons
- `lua/config/treesitter.lua`: parser list and highlighting
- `lua/config/lsp.lua`: Mason, LSP, completion, formatting, and the language keymaps
- `lua/config/review.lua`: codediff and agent-review.nvim setup, review keymaps and Rex tab status (see the top-level README)
- `lua/config/review_rex.lua`: delivers review rounds and approvals to the agent's Rex pane
- `markdown-preview.nvim`: Markdown preview in a browser

## Keymaps

The leader key is Space. Pause after any prefix (Space, `Space f`, `g`, `gr`, ...) and which-key
lists what follows. `Space ?` searches all keymaps by description, so typing "usages" finds
`grr`; `Space k` shows only this buffer's keys.

> **Changed:** `gr` is no longer "Find references". It used to be a buffer-local `nowait` mapping
> that swallowed Neovim's longer `gr*` keys. `gr` is now a prefix: use **`grr`** (or `Space fu`)
> for usages. `gra`, `gri`, `grn` and `grt` keep their native meaning.

**Find and discover**

| Key | Action |
| --- | --- |
| `Space ?` | Search keymaps by description |
| `Space k` | Keymaps of this buffer (which-key) |
| `Space ff` / `Space fg` / `Space fb` | Find files / search text / find buffers |
| `Space fh` | Help tags: native motions, commands and options |
| `Space fd` | Diagnostics |
| `Space n` | Toggle file tree |
| `Space lg` | LazyGit |
| `S-h` / `S-l`, `Space bp`, `Space bc` | Previous / next buffer, pick, close |

**Code navigation** (buffers with a language server; each key only when the server supports it)

| Key | Action |
| --- | --- |
| `gd` / `gI` / `gy` | Definition / implementation / type definition |
| `gD` | TypeScript/JavaScript: source definition (skips `.d.ts`) |
| `K` | Hover (press again to enter the window) |
| `grr`, `Space fu` | Find usages / references (Telescope, with preview) |
| `Space fs` / `Space fS` | Symbols in this file / in the workspace |
| `Space li` / `Space lo` | Incoming calls (callers) / outgoing calls |
| `gra` or `Space la`, `grn` or `Space lr` | Code action, rename |
| `gri`, `grt`, `grx`, `gO` | Implementation, type definition, code lens, outline (native names) |
| `Space ld` / `Space lf` | Line diagnostics / format buffer |
| `Ctrl-o` / `Ctrl-i` | Jump back / forward, e.g. back to the diff after following a reference |
| `Ctrl-s` (insert) | Signature help (also opens on `(` and `,`) |

In a buffer without a language server, such as a historical revision in codediff, none of these
are mapped, so which-key shows no LSP actions there.

**Diff** ([codediff](https://github.com/esmuellert/codediff.nvim), in the review tab or after `:CodeDiff main`)

| Key | Action |
| --- | --- |
| `g?` | All codediff keys of this buffer |
| `Tab` / `Shift-Tab` | Next / previous changed file (wraps around; also in the explorer) |
| `]c` / `[c` | Next / previous change |
| `Space n` / `Space e` | Toggle / focus the file sidebar (`Space n` is the file tree key everywhere else) |
| `i` (explorer) | Folder tree or flat list (the tree is the default) |
| `R` (explorer) | Refresh the file list |
| `t` / `gc` | Side-by-side or inline layout / fold unchanged lines |
| `Space hs` / `Space hu`, `-` | Stage / unstage the hunk, stage the file |
| `q` | Close the diff tab |

Long lines wrap in both layouts. Side by side, a changed line that wraps to a different height on each
side shifts the rows below it. In the inline layout, deleted lines are virtual text, which Neovim
cuts off instead of wrapping.

Keys that discard changes (`Space hr`, `X` in the explorer) are off: a review never drops the
agent's work.

**Review** (see the top-level README)

| Key | Action |
| --- | --- |
| `Space rc` | Comment on the line or visual range (floating editor: `:w` saves, `q` cancels, `gs` inserts a suggestion) |
| `Space re` / `Space rd` | Edit / delete the draft comment on this line |
| `Space rl` / `Space rg` | List comments in quickfix / jump to a comment |
| `Space rs` / `Space rx` | Send drafts to the agent / export them to Markdown |
| `Space ri` / `Space rf` | Changes since the last round / full review |
| `Space rv` / `Space ru` | Toggle file viewed (on a folder: all its files) / next unviewed file |
| `Space rr` / `Space ro` | Resolve / reopen the thread on this line |
| `Space rt` | Review chat: every comment and agent reply as a conversation, round by round (`Enter` goes to a comment or shows its fix commit, `]]` / `[[` next / previous thread, `R` / `o` resolve / reopen, `f` filter, `q` closes) |
| `:ReviewApprove` | Approve the reviewed commit (command only, no key) |

Native LSP completion confirms the selected item with `Ctrl-Y` and shows the item's documentation
in a popup next to the menu.

## Tests

`tests/review-rex/run.sh [agent-review.nvim checkout]` (default: the copy `vim.pack` installed) runs the review setup headless against a
fake `rex` in a disposable repository: legacy state migration, failed, uncertain and successful
sends, the round message format, reply import, stale and dirty approval refusal, the approval
message with its SHA, and the automatic quit. Nothing reaches Rex or a real branch.

`tests/keymaps/run.sh` checks the keys above headless with fake language servers: capability
gating, one registration per key when two servers attach, typed keys reaching Telescope, no LSP
keys in plain or historical codediff buffers, codediff's `g?`, the discard keys being off,
the sidebar toggle, and wrapped diff panes.

## Maintenance

- Update plugins with `:lua vim.pack.update()` (one plugin: `:lua vim.pack.update({ "agent-review.nvim" })`).
  It opens a confirmation tab: `:write` applies the updates, `:quit` discards them. Then `:restart`.
  Neovim 0.12 has no `:packupdate` command. Run `backup.sh` afterwards to record `nvim-pack-lock.json`.
- Update Treesitter parsers with `:TSUpdate`.
- Inspect or change language-server packages with `:Mason`.
- Check the setup with `:checkhealth vim.lsp mason nvim-treesitter which-key`.
- `:verbose nmap gr` shows which file set each `gr*` key.

To add a plugin, add its repository to `packages.lua`. To remove one, remove
its entry, restart, then run `:packdel <name>`.

To add or remove a language, update both the parser list in `treesitter.lua`
and the server list in `lsp.lua`. Add a preferred formatter there only when
that language should format on save.
