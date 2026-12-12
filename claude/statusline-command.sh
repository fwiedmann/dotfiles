#!/bin/bash
# Claude Code status line: dir + git branch, model, context %, rate limits.
input=$(cat)

dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(echo "$input" | jq -r '.model.display_name // empty')
ctx=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
five=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

out=""
sep=$(printf ' \033[2m|\033[0m ')

# Directory and git branch (no optional locks, no network)
if [ -n "$dir" ]; then
  out=$(printf '\033[34m%s\033[0m' "$(basename "$dir")")
  branch=$(git -C "$dir" --no-optional-locks symbolic-ref --short -q HEAD 2>/dev/null \
    || git -C "$dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    mark=""
    [ -n "$(git -C "$dir" --no-optional-locks status --porcelain 2>/dev/null | head -n 1)" ] && mark="*"
    out="$out $(printf '\033[35m(%s%s)\033[0m' "$branch" "$mark")"
  fi
fi

[ -n "$model" ] && out="$out$sep$(printf '\033[36m%s\033[0m' "$model")"
[ -n "$ctx" ] && out="$out$sep$(printf 'ctx %.0f%%' "$ctx")"

rl=""
[ -n "$five" ] && rl="5h:$(printf '%.0f' "$five")%"
[ -n "$week" ] && rl="${rl:+$rl }7d:$(printf '%.0f' "$week")%"
[ -n "$rl" ] && out="$out$sep$rl"

printf '%s' "$out"
