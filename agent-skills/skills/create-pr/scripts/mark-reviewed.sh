#!/usr/bin/env bash
set -euo pipefail

# Records that a commit was self-reviewed, so the pr-draft-gate hook lets a ready
# `gh pr create` (or `gh pr ready`) through. Run from inside the local checkout or
# worktree of the branch.
#   mark-reviewed.sh <owner/repo>              marks the local HEAD; it must be pushed to its upstream.
#   mark-reviewed.sh <owner/repo> <pr-number>  marks the PR head; the local HEAD must equal it.
# Marker: ${PR_SELF_REVIEW_DIR:-~/.claude/pr-self-review}/<owner>-<repo>-<sha>

PR_SELF_REVIEW_DIR="${PR_SELF_REVIEW_DIR:-$HOME/.claude/pr-self-review}"

usage() {
  echo "Usage: mark-reviewed.sh <owner/repo> [<pr-number>]"
  echo "Run from inside the checkout of the branch, after the review fixes are pushed."
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

repo="${1:-}"
number="${2:-}"

if [[ ! "$repo" =~ ^[^/]+/[^/]+$ || ( -n "$number" && ! "$number" =~ ^[0-9]+$ ) ]]; then
  usage >&2
  exit 2
fi

local_sha="$(git rev-parse HEAD)"

if [[ -n "$number" ]]; then
  # The PR head commit as GitHub sees it.
  remote_sha="$(gh pr view "$number" -R "$repo" --json headRefOid --jq '.headRefOid')"
  what="PR head"
else
  git fetch --quiet "$(git config "branch.$(git branch --show-current).remote" || echo origin)" 2>/dev/null || true
  remote_sha="$(git rev-parse --verify --quiet '@{upstream}' || true)"
  what="upstream"
fi

if [[ -z "$remote_sha" || "$local_sha" != "$remote_sha" ]]; then
  echo "local HEAD ${local_sha} != ${what} ${remote_sha:-<none>}: push first (or you are in the wrong worktree)" >&2
  exit 1
fi

# Same key the hook computes: base repo, lower-cased, owner and name joined by "-".
key="$(tr '[:upper:]' '[:lower:]' <<< "${repo/\//-}")"
marker="${PR_SELF_REVIEW_DIR}/${key}-${local_sha}"

mkdir -p "$PR_SELF_REVIEW_DIR"
touch "$marker"
echo "$marker"
