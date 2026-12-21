#!/usr/bin/env bash
# Check which-key and the navigation keys of this Neovim config headless, with fake language servers.
# Uses the plugins vim.pack installed (start nvim once first).
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
nvim_dir=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/config" "$work/state"
ln -s "$nvim_dir" "$work/config/nvim"

status=0
RESULTS="$work/results.txt" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" \
	timeout 60 nvim --headless --cmd "autocmd VimEnter * ++once lua vim.schedule(function() dofile([[$here/test.lua]]) end)" >/dev/null 2>&1 || status=$?
cat "$work/results.txt"
[[ $status -eq 0 ]] || { echo "nvim exited with $status"; exit 1; }
! grep -q '^FAIL' "$work/results.txt"
