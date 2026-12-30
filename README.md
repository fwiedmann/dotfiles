# Dotfiles

## Required software

- [misspell](https://github.com/client9/misspell)
- [markdownlint](https://github.com/DavidAnson/markdownlint)
- [eslint_d](https://github.com/mantoni/eslint_d.js/)
- [revive](https://revive.run/)

## Terminal emulator

- [Ghostty](https://ghostty.org/) with the Alucard theme in `ghostty/themes/Alucard`
- [oh-my-ZSH](https://ohmyz.sh/)
- [powerlevel10k](https://github.com/romkatv/powerlevel10k#oh-my-zsh)
- [JetBrainsMono Nerd Font Mono Regular](https://github.com/ryanoasis/nerd-fonts/blob/master/patched-fonts/JetBrainsMono/Ligatures/Regular/complete/JetBrains%20Mono%20Regular%20Nerd%20Font%20Complete%20Mono.ttf)

## pi agent

Tracked under `pi/agent/`: settings, themes, zentui, extensions, and `npm/package.json`. Skills come from packages, see [Agent skills](#agent-skills).
`backup.sh` copies from `~/.pi/agent`. `bootstrap.sh` copies tracked files back, overwriting matching files but leaving untracked local files in place.
Sessions, `auth.json`, and `npm/node_modules` remain under `~/.pi/agent` and are not copied into the repository.

## Agent skills

Own skills live once, in `agent-skills/skills/`. Claude Code and pi read that folder in place, so an edit is live in both without a copy. Run `/reload-skills` in Claude Code or `/reload` in pi when a session does not show it.

| Skills | Claude Code | pi |
|---|---|---|
| Own | plugin `felix@dotfiles`, `/felix:<skill>` | package `agent-skills/`, `/skill:<skill>` |
| [Matt Pocock's](https://github.com/mattpocock/skills) | plugin `mattpocock-skills@claude-plugins-official`, `/mattpocock-skills:<skill>` | git package in `pi/agent/settings.json`, `/skill:<skill>` |
| Work | plugin `work` in `~/.claude/skills/work/`, `/work:<skill>` | none |

This repo is public. Keep work skills in `~/.claude/skills/work/`, never in `agent-skills/`.
`.claude-plugin/marketplace.json` makes this checkout a Claude Code marketplace. `bootstrap.sh` adds it and installs both plugins. If you move the checkout, add the marketplace again from the new path.
Pull requests go through `/adaptive:pr`, from the `adaptive` plugin in a private repo that is linked as `~/.claude/skills/adaptive`. `claude/CLAUDE.md`, `review-gate` and `claude/hooks/pr-draft-gate.sh` rely on it.
Do not copy a skill of the same name into `~/.claude/skills/`: it shows up a second time, without the prefix.
Update Matt's skills with `claude plugin update mattpocock-skills@claude-plugins-official` and `pi update --extensions`.

## Claude Code

`bootstrap.sh` also installs the Archify skills (`archify`, `archify-pr`) with the `skills` CLI when they are missing. The `walkthrough-reviewer` HTML format draws its diagrams with them.
`claude/CLAUDE.md` is the pi `AGENTS.md` with Claude tool names, and `claude/agents/` holds subagents in Claude's format.
`claude/hooks/pr-draft-gate.sh` is a PreToolUse hook: a ready (non-draft) `gh pr create` needs the review marker that `/adaptive:pr` writes for the local HEAD, and `gh pr ready` needs it for the PR head. So `/adaptive:review` and the Neovim review run locally before a PR is ready, and the PR opens ready with the review evidence in its body.
Register it in `~/.claude/settings.json` (not tracked) under `hooks.PreToolUse` with matcher `Bash` and command `bash "$HOME/.claude/hooks/pr-draft-gate.sh"`.
`claude/hooks/push-gate.py` is a PreToolUse hook that asks before a `git push` to the default branch or to a branch where GitHub restricts direct pushes, and when GitHub does not say if it does. When the command does not show where the push goes, it refuses and tells the agent how to write the push out, so you are not asked. It needs `gh`. It does not see a push inside a script, an alias, `bash -c` or `eval`.
Register it the same way with command `python3 -I "$HOME/.claude/hooks/push-gate.py"`.
Both hooks read the command through `claude/hooks/shell_commands.py`, so copy all three files to `~/.claude/hooks/`. Tests: `python3 claude/tests/push_gate_test.py` and `python3 claude/tests/pr_draft_gate_test.py`.
`claude/statusline-command.sh` is the status line: folder and git branch (`*` when dirty), model, context used, and 5h/7d rate limits. It needs `jq`.
Register it in `~/.claude/settings.json` with `"statusLine": {"type": "command", "command": "bash ~/.claude/statusline-command.sh"}`.
`bootstrap.sh` also installs the [pstack](https://github.com/cursor/plugins/tree/main/pstack) plugin (`pstack@cursor-plugins`) from Cursor's plugin repo when it is missing. Its skills take a `pstack:` prefix, such as `/pstack:poteto-mode`.
Its model choices live in `claude/rules/pstack-models.md`, which `bootstrap.sh` copies to `~/.claude/rules/`, where Claude Code loads every `.md` file into each session. To change them, run `/pstack:setup-pstack`, then `backup.sh`.
`bootstrap.sh` registers the [Hex](https://github.com/anomalyco/hex) MCP server (`hex mcp`) in the user scope when `hex` is installed and the server is missing. It serves the meetings Hex recorded on this machine, read-only.
`bootstrap.sh` also registers the [mcpvault](https://github.com/bitbonsai/mcpvault) Obsidian MCP server (`obsidian`, pinned to 0.19.1, run with `npx`) on `~/Documents/Felix Obsidian Vault` when the vault exists and the server is missing.
It reads and writes the vault folder directly, so Obsidian need not run and no plugin is needed. To upgrade, change the version in `bootstrap.sh`, then run `claude mcp remove obsidian -s user` and the bootstrap again.
`backup.sh` copies `CLAUDE.md`, the status line script and the tracked agents, hooks and rules back from `~/.claude`. It does not touch skills.

## Rex and agent reviews

`rex/init.lua` is the [Rex](https://www.superlogical.com/rex) config. It adds the **Review Agent Branch** action.
It also adds **Toggle prwatch Overlay** on `ctrl+cmd+p`, which runs `~/go/bin/prwatch` in a floating pane over the current tab.
Press the key again to minimize the pane while prwatch keeps running, and once more to bring it back. Quitting prwatch closes the pane.
prwatch runs once per machine, so there is one overlay: pressing the key in another tab or session closes it there and starts prwatch again in the current tab.

Agents work in worktree branches and merge only after you review them (`felix:review-gate` skill):

1. The agent commits, records the review context in the branch's git config (`reviewBase`, `reviewAgent`), and runs `bin/review-open`.
   You can also run the Rex action yourself; it asks which agent worktree when there are several.
2. A Rex tab `Review: <branch>` opens Neovim with [codediff](https://github.com/esmuellert/codediff.nvim) against the merge base.
3. Comment with `<leader>rc` and send with `<leader>rs` (`:ReviewSend`). The agent gets one line pointing at a Markdown file with the comments and at the JSON file for its replies, which the tab imports and shows under each comment. The tab stays open for more rounds: `<leader>ri` shows only the commits since the last round, `<leader>rv` marks files viewed, `<leader>rr` resolves a thread.
4. `:ReviewApprove` tells the agent to merge the reviewed commit (`Review approved for <branch> (<worktree>) at <sha>`) and closes the tab. It refuses while the worktree is dirty or `HEAD` moved since the diff was loaded; run `:ReviewRefresh` after reviewing new commits.

The comments, rounds and approval checks come from [agent-review.nvim](https://github.com/fwiedmann/agent-review.nvim) (private for now), installed by `vim.pack` over SSH and pinned in `nvim/nvim-pack-lock.json`. `nvim/lua/config/review.lua` configures it, and `nvim/lua/config/review_rex.lua` delivers rounds and approvals to the agent's Rex pane.
Review state lives in `~/.local/state/nvim/agent-review/`. Files from the old module in `~/.local/state/nvim/review/` are copied over on first use and left in place.

To roll back, revert the commit that switched to the plugin and run `bootstrap.sh`. The old module reads its files in `~/.local/state/nvim/review/` again. Rounds sent after the switch exist only in the new state directory.

`bootstrap.sh` installs `review-open` to `~/.local/bin` and the config to `~/.config/rex/`.

## Neovim

See [nvim/README.md](./nvim/README.md).

## Brew

Install from the Brewfile:

```bash
brew bundle
```

`backup.sh` does not regenerate the Brewfile. Edit it when you add or drop packages.
