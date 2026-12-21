#!/bin/bash

set -e

rm -rf $HOME/.config/nvim
cp -r nvim $HOME/.config/

cp ./.fwiedmann.omp.json $HOME/

mkdir -p "$HOME/.local/bin" "$HOME/.config/rex"
cp bin/review-open "$HOME/.local/bin/review-open"
cp rex/init.lua "$HOME/.config/rex/init.lua"

mkdir -p "$HOME/.config/ghostty/themes"
cp ghostty/config "$HOME/.config/ghostty/config"
cp -R ghostty/themes/. "$HOME/.config/ghostty/themes/"

mkdir -p "$HOME/.pi/agent/themes" "$HOME/.pi/agent/skills" "$HOME/.pi/agent/extensions" "$HOME/.pi/agent/npm"
cp pi/agent/settings.json "$HOME/.pi/agent/settings.json"
cp pi/agent/AGENTS.md "$HOME/.pi/agent/AGENTS.md"
cp pi/agent/zentui.json "$HOME/.pi/agent/zentui.json"
cp pi/agent/npm/package.json "$HOME/.pi/agent/npm/package.json"
cp -R pi/agent/themes/. "$HOME/.pi/agent/themes/"
cp -R pi/agent/skills/. "$HOME/.pi/agent/skills/"
cp -R pi/agent/extensions/. "$HOME/.pi/agent/extensions/"
cp -R pi/agent/agents/ "$HOME/.pi/agent/agents/"

# Claude Code: shares the pi skills. code-review is skipped because a work-provided
# skill of that name already lives in ~/.claude/skills. Other local skills and agents are left alone.
mkdir -p "$HOME/.claude/skills" "$HOME/.claude/agents" "$HOME/.claude/hooks" "$HOME/.claude/rules"
cp claude/CLAUDE.md "$HOME/.claude/CLAUDE.md"
cp -R claude/agents/. "$HOME/.claude/agents/"
cp -R claude/hooks/. "$HOME/.claude/hooks/"
cp -R claude/rules/. "$HOME/.claude/rules/"
cp claude/statusline-command.sh "$HOME/.claude/statusline-command.sh"
rsync -a --exclude 'code-review/' --exclude '.DS_Store' pi/agent/skills/ "$HOME/.claude/skills/"
# Claude-only skills (not shared with pi), such as create-pr, which pr-draft-gate.sh depends on.
rsync -a --exclude '.DS_Store' claude/skills/ "$HOME/.claude/skills/"

# Archify skills (diagrams for the walkthrough-reviewer HTML format). Installed with the official
# skills CLI, not tracked here (500+ files). Unpinned: installs the current release; tested with 3.3.5.
if command -v npx >/dev/null && [ ! -d "$HOME/.claude/skills/archify" ]; then
  npx -y skills@latest add https://archify.si --skill archify --skill archify-pr --agent claude-code --global --copy --yes
fi

# pstack (Lauren Tan's skill stack) from Cursor's official plugin repo, which is also a Claude Code
# marketplace. Unpinned: installs the current release; tested with 0.15.51. Update with
# `claude plugin marketplace update cursor-plugins` and `claude plugin update pstack@cursor-plugins`.
if command -v claude >/dev/null; then
  claude plugin marketplace list 2>/dev/null | grep -q 'cursor-plugins' || claude plugin marketplace add cursor/plugins
  claude plugin list 2>/dev/null | grep -q 'pstack@cursor-plugins' || claude plugin install pstack@cursor-plugins --scope user
fi

# Hex MCP server (read-only access to meetings Hex recorded). Needs the hex cask from the Brewfile.
if command -v claude >/dev/null && command -v hex >/dev/null && ! claude mcp get hex >/dev/null 2>&1; then
  claude mcp add --scope user hex -- hex mcp
fi

# Obsidian MCP server (mcpvault). Reads and writes the vault folder directly, so Obsidian need not run.
# Pinned so a new release does not run unreviewed. Needs node@24 from the Brewfile.
OBSIDIAN_VAULT="$HOME/Documents/Felix Obsidian Vault"
if command -v claude >/dev/null && command -v npx >/dev/null && [ -d "$OBSIDIAN_VAULT" ] && ! claude mcp get obsidian >/dev/null 2>&1; then
  claude mcp add --scope user obsidian -- npx -y @bitbonsai/mcpvault@0.19.1 "$OBSIDIAN_VAULT"
fi
