#!/bin/bash

set -e
cp ~/.zshrc .
cp ~/.p10k.zsh .
cp ~/.env .

rm -rf nvim
mkdir -p nvim
rsync -a --exclude '.cursor' --exclude '.DS_Store' "$HOME/.config/nvim/" nvim/

mkdir -p bin rex
cp "$HOME/.local/bin/review-open" bin/review-open
cp "$HOME/.config/rex/init.lua" rex/init.lua

mkdir -p ghostty/themes
if [ -f "$HOME/.config/ghostty/config" ]; then
  cp "$HOME/.config/ghostty/config" ghostty/config
fi
if [ -d "$HOME/.config/ghostty/themes" ]; then
  cp -R "$HOME/.config/ghostty/themes/." ghostty/themes/
fi

mkdir -p pi/agent/themes pi/agent/skills pi/agent/extensions pi/agent/npm
cp "$HOME/.pi/agent/settings.json" pi/agent/settings.json
cp "$HOME/.pi/agent/AGENTS.md" pi/agent/AGENTS.md
cp "$HOME/.pi/agent/zentui.json" pi/agent/zentui.json
cp "$HOME/.pi/agent/npm/package.json" pi/agent/npm/package.json
cp -R "$HOME/.pi/agent/themes/." pi/agent/themes/
cp -R "$HOME/.pi/agent/skills/." pi/agent/skills/
cp -R "$HOME/.pi/agent/extensions/." pi/agent/extensions/
cp -R "$HOME/.pi/agent/agents/" pi/agent/agents/

# Claude Code: shared skills are sourced from pi/agent/skills; CLAUDE.md, our agents, hooks, rules and the
# Claude-only skills in claude/skills are copied back.
mkdir -p claude/agents
cp "$HOME/.claude/CLAUDE.md" claude/CLAUDE.md
for f in claude/agents/*.md claude/hooks/* claude/rules/*.md claude/statusline-command.sh; do
  cp "$HOME/.claude/${f#claude/}" "$f"
done
# Claude-only skills: only the ones already tracked under claude/skills.
for d in claude/skills/*/; do
  rsync -a --exclude '.DS_Store' "$HOME/.claude/skills/$(basename "$d")/" "$d"
done
