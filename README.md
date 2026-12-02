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

Tracked under `pi/agent/`: settings, themes, zentui, skills, extensions, and `npm/package.json`.
`backup.sh` copies from `~/.pi/agent`. `bootstrap.sh` copies tracked files back, overwriting matching files but leaving untracked local files in place.
Sessions, `auth.json`, and `npm/node_modules` remain under `~/.pi/agent` and are not copied into the repository.

## Claude Code

Claude Code reuses the pi skills in `pi/agent/skills/`; there is no separate copy. `bootstrap.sh` syncs them into `~/.claude/skills/`, skipping `code-review`, since a work-provided skill already uses that name.
`claude/CLAUDE.md` is the pi `AGENTS.md` with Claude tool names, and `claude/agents/` holds subagents in Claude's format.
`backup.sh` copies `CLAUDE.md` and the tracked agents back from `~/.claude`. Edit skills under `~/.pi/agent/skills`, not `~/.claude/skills`, or the next backup drops your changes.

## Neovim

See [nvim/README.md](./nvim/README.md).

## Brew

Install from the Brewfile:

```bash
brew bundle
```

`backup.sh` does not regenerate the Brewfile. Edit it when you add or drop packages.
