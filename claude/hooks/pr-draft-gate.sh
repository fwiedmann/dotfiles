#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash) enforcing /adaptive:pr: a PR becomes ready only after the
# local /adaptive:review of its head commit.
#   - A ready `gh pr create` (no --draft / -d) needs the review marker that the `mark` command of
#     /adaptive:pr writes for the commit: ${PR_SELF_REVIEW_DIR:-~/.claude/pr-self-review}/<owner>-<repo>-<sha>.
#   - `gh pr ready` needs the same marker for the PR's current head commit.
# Reads the hook JSON on stdin. Denies with a reason on stdout; prints nothing to allow.
# shell_commands.py, next to this file, finds the commands and the folder they run in.
set -euo pipefail

PR_SELF_REVIEW_DIR="${PR_SELF_REVIEW_DIR:-$HOME/.claude/pr-self-review}"
HOOKS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
FROM_WORKTREE="cd /full/path/of/the/worktree && gh pr create ..."

# deny <reason>: block the tool call and tell the agent why.
deny() {
	jq -n --arg reason "$1" '{hookSpecificOutput: {
		hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
	exit 0
}

# option <args json> <long> <short>: the value of an option (--repo x, --repo=x, -R x), or nothing.
option() {
	jq -r --arg long "$2" --arg short "$3" '
		. as $args | first(range(length) as $i | ($args[$i] // "")
			| if . == $long or . == $short then $args[$i + 1] // empty
			  elif startswith($long + "=") then ltrimstr($long + "=") else empty end) // empty' <<<"$1"
}

# has_flag <args json> <flags regex>: whether one of the flags is set, also as --flag=value.
has_flag() {
	jq -e --arg flags "^($2)(=|$)" 'any(.[]; . != null and test($flags))' <<<"$1" >/dev/null
}

check_create() {
	local args="$1" dir="$2"
	local repo branch ref=HEAD head key

	has_flag "$args" '--draft|-d' && return 0

	[[ -d "$dir" ]] ||
		deny "pr-draft-gate cannot tell which folder this runs in. Nothing ran. Run it as its own command with the path written out: $FROM_WORKTREE"
	repo=$(option "$args" --repo -R)
	if [[ -z "$repo" ]]; then
		repo=$(cd "$dir" && gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null) ||
			deny "pr-draft-gate could not resolve the repo to check the review marker. Pass -R <owner/repo>, or run from the branch checkout."
	fi
	# --head names the branch of the PR, also when the command runs in another checkout of the repo.
	branch=$(option "$args" --head -H)
	[[ -z "$branch" ]] || ref="refs/heads/${branch#*:}"
	head=$(git -C "$dir" rev-parse --verify --quiet "$ref" 2>/dev/null) ||
		deny "pr-draft-gate could not read the commit of $ref in $dir. Run it from the branch checkout: $FROM_WORKTREE"
	key=$(tr '[:upper:]' '[:lower:]' <<<"${repo/\//-}")

	if [[ ! -e "$PR_SELF_REVIEW_DIR/$key-$head" ]]; then
		deny "Commit ${head:0:12} of $repo ($ref in $dir) has no review marker. If that is not the commit of this PR, run it from the worktree: $FROM_WORKTREE. Otherwise follow /adaptive:pr: run /adaptive:review, get the user's Neovim review, push, run its mark command for $repo as a command of its own, then open the PR without --draft."
	fi
}

check_ready() {
	local args="$1" dir="$2"
	local repo number pr key head

	has_flag "$args" '--undo' && return 0

	repo=$(option "$args" --repo -R)
	number=$(jq -r 'first(.[] | select(. != null and test("^[0-9]+$"))) // empty' <<<"$args")

	pr=$(cd "${dir:-/}" && gh pr view ${number:+"$number"} ${repo:+-R "$repo"} \
		--json headRefOid,url --jq '[.headRefOid, .url] | @tsv' 2>/dev/null) ||
		deny "pr-draft-gate could not look up the PR to check its review marker. Pass the PR number and -R <owner/repo>, or run from the PR branch."
	head=${pr%%$'\t'*}
	if [[ -z "$repo" ]]; then
		# https://github.com/<owner>/<repo>/pull/<n>
		repo=$(sed -E 's#^https://[^/]+/([^/]+/[^/]+)/pull/.*#\1#' <<<"${pr#*$'\t'}")
	fi
	key=$(tr '[:upper:]' '[:lower:]' <<<"${repo/\//-}")

	if [[ ! -e "$PR_SELF_REVIEW_DIR/$key-$head" ]]; then
		deny "PR head ${head:0:12} of $repo has no review marker. Follow /adaptive:pr: run /adaptive:review on that commit, push, run its mark command for $repo, then gh pr ready <pr> -R $repo."
	fi
}

main() {
	local input subcommand calls call
	input=$(cat)

	for subcommand in create ready; do
		# A cheap test first, because this hook sees every Bash call.
		[[ "$input" =~ gh\ +pr\ +$subcommand ]] || continue
		calls=$(python3 -I "$HOOKS_DIR/shell_commands.py" "$subcommand" <<<"$input" 2>/dev/null) ||
			deny "pr-draft-gate could not read this command. Nothing ran. Run gh pr $subcommand as its own command. If this only contains that text, write the text with the Write tool."
		while IFS= read -r call; do
			[[ -z "$call" ]] || "check_$subcommand" "$(jq -c .args <<<"$call")" "$(jq -r '.dir // ""' <<<"$call")"
		done <<<"$calls"
	done
}

main
