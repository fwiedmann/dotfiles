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

mkdir -p "$HOME/.pi/agent/themes" "$HOME/.pi/agent/extensions" "$HOME/.pi/agent/npm"
cp pi/agent/settings.json "$HOME/.pi/agent/settings.json"
cp pi/agent/AGENTS.md "$HOME/.pi/agent/AGENTS.md"
cp pi/agent/zentui.json "$HOME/.pi/agent/zentui.json"
cp pi/agent/npm/package.json "$HOME/.pi/agent/npm/package.json"
cp -R pi/agent/themes/. "$HOME/.pi/agent/themes/"
cp -R pi/agent/extensions/. "$HOME/.pi/agent/extensions/"
cp -R pi/agent/agents/ "$HOME/.pi/agent/agents/"

# Claude Code. Skills are not copied: they come from the plugins installed below.
mkdir -p "$HOME/.claude/agents" "$HOME/.claude/hooks" "$HOME/.claude/rules"
cp claude/CLAUDE.md "$HOME/.claude/CLAUDE.md"
cp -R claude/agents/. "$HOME/.claude/agents/"
cp -R claude/hooks/. "$HOME/.claude/hooks/"
cp -R claude/rules/. "$HOME/.claude/rules/"
cp claude/statusline-command.sh "$HOME/.claude/statusline-command.sh"

# Archify skills (diagrams for the walkthrough-reviewer HTML format). Installed with the official
# skills CLI, not tracked here (500+ files). Unpinned: installs the current release; tested with 3.3.5.
if command -v npx >/dev/null && [ ! -d "$HOME/.claude/skills/archify" ]; then
  npx -y skills@latest add https://archify.si --skill archify --skill archify-pr --agent claude-code --global --copy --yes
fi

# Own skills: the felix plugin in agent-skills/. This checkout is the marketplace and Claude Code reads
# the plugin in place, so an edit here is live without a copy or an update.
if command -v claude >/dev/null; then
  claude plugin marketplace list 2>/dev/null | grep -qw 'dotfiles' || claude plugin marketplace add "$PWD"
  claude plugin list 2>/dev/null | grep -q 'felix@dotfiles' || claude plugin install felix@dotfiles --scope user
fi

# Matt Pocock's skills, from the official marketplace. pi loads them from his git repo (pi/agent/settings.json).
if command -v claude >/dev/null; then
  claude plugin list 2>/dev/null | grep -q 'mattpocock-skills@' || claude plugin install mattpocock-skills@claude-plugins-official --scope user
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
