#!/usr/bin/env bash
# Exercise this Neovim config's review setup (agent-review.nvim + config/review_rex.lua) headless
# against a fake `rex` CLI in a disposable repository. Nothing reaches Rex or any real branch.
#
# Usage: nvim/tests/review-rex/run.sh [PLUGIN_DIR]
#   PLUGIN_DIR  agent-review.nvim checkout to test (default: the copy vim.pack installed)
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
nvim_dir=$(cd "$here/../.." && pwd)
plugin=${1:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/core/opt/agent-review.nvim}
[[ -d "$plugin" ]] || { echo "no agent-review.nvim at $plugin; start nvim once or pass a checkout" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/config" "$work/state/nvim/review" "$work/repo"
cp "$here/fake-rex" "$work/bin/rex"
ln -s "$nvim_dir" "$work/config/nvim"

cd "$work/repo"
git init -q -b main
git config user.email test@example.com
git config user.name test
printf 'a\nb\nc\n' >f.txt
git add f.txt
git commit -qm base
git switch -qc feature
printf 'a\nB\nc\nd\n' >f.txt
git commit -qam feature

# A pre-plugin review file for this worktree, to check the migration.
slug=$(git rev-parse --show-toplevel | sed 's/[^A-Za-z0-9._-]/_/g')
cp "$plugin/tests/fixtures/legacy-session.json" "$work/state/nvim/review/${slug}__feature.json"

status=0
PATH="$work/bin:$PATH" FAKE_REX_LOG="$work/rex.log" RESULTS="$work/results.txt" \
	REVIEW_AGENT_BLOCK=block:fake REVIEW_BRANCH=feature \
	XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" \
	timeout 90 nvim --headless --cmd "set rtp^=$plugin" -c "luafile $here/test.lua" >/dev/null 2>&1 || status=$?

cat "$work/results.txt"
if [[ $status -ne 0 ]]; then
	echo "nvim exited with $status (the config should quit by itself after the approval)"
	exit 1
fi
! grep -q '^FAIL' "$work/results.txt"
