#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash) enforcing the create-pr skill: a PR becomes ready only after
# the local self-review (/simplify, /code-review) of its head commit.
#   - A ready `gh pr create` (no --draft / -d) needs the self-review marker that create-pr's
#     mark-reviewed.sh writes for the local HEAD: ${PR_SELF_REVIEW_DIR:-~/.claude/pr-self-review}/<owner>-<repo>-<sha>.
#   - `gh pr ready` needs the same marker for the PR's current head commit.
#   A command that runs mark-reviewed.sh and then the gh command (chained with &&) passes.
# Reads the hook JSON on stdin. Denies with a reason on stdout; prints nothing to allow.
set -euo pipefail

PR_SELF_REVIEW_DIR="${PR_SELF_REVIEW_DIR:-$HOME/.claude/pr-self-review}"
# Where a command starts: line start, or after ; & | ( or $(. A heuristic: quoted text after one of
# those still matches.
CMD_START='(^|[;&|(]|\$\()[[:space:]]*'

# deny <reason>: block the tool call and tell the agent why.
deny() {
	jq -n --arg reason "$1" '{hookSpecificOutput: {
		hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
	exit 0
}

# gh_pr_args <command> <subcommand>: print the arguments after `gh pr <subcommand>`, up to the next
# shell operator.
gh_pr_args() {
	local command="$1" subcommand="$2"
	grep -oE "${CMD_START}gh +pr +$subcommand([^;&|)]*)" <<<"$command" | head -n 1 |
		sed -E "s/^.*gh +pr +$subcommand//"
}

# command_dir <command> <cwd>: the directory a leading `cd <dir> &&` moves to, else <cwd>.
command_dir() {
	local dir
	dir=$(grep -oE "${CMD_START}cd +[^;&|]+&&" <<<"$1" | tail -n 1 | sed -E 's/^.*cd +//; s/ *&&$//' || true)
	dir=${dir#\"}; dir=${dir%\"}; dir=${dir#\'}; dir=${dir%\'}
	dir=${dir/#\~/$HOME}
	[[ -n "$dir" && "$dir" != /* ]] && dir="$2/$dir"
	echo "${dir:-$2}"
}

check_create() {
	local command="$1" args="$2" cwd="$3"
	local repo head key

	grep -qE '(^|[[:space:]])(--draft|-d)([[:space:]]|=|$)' <<<"$args" && return 0
	grep -qE "mark-reviewed\.sh[^;|]*&&[[:space:]]*gh +pr +create" <<<"$command" && return 0

	cwd=$(command_dir "$command" "$cwd")
	repo=$(grep -oE '(-R|--repo)[ =]+[^ ]+' <<<"$args" | sed -E 's/^(-R|--repo)[ =]+//' | head -n 1 || true)
	if [[ -z "$repo" ]]; then
		repo=$(cd "$cwd" && gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null) ||
			deny "pr-draft-gate could not resolve the repo to check the self-review marker. Pass -R <owner/repo>, or run from the branch checkout."
	fi
	head=$(git -C "$cwd" rev-parse HEAD 2>/dev/null) ||
		deny "pr-draft-gate could not read the local HEAD in $cwd. Run it from the branch checkout (cd <worktree> && ...)."
	key=$(tr '[:upper:]' '[:lower:]' <<<"${repo/\//-}")

	if [[ ! -e "$PR_SELF_REVIEW_DIR/$key-$head" ]]; then
		deny "Local HEAD ${head:0:12} of $repo has no self-review marker. Follow the create-pr skill: review locally (step 3 Neovim review if non-trivial, step 4 /simplify then /code-review high --fix until READY), push, run ~/.claude/skills/create-pr/scripts/mark-reviewed.sh $repo, then open the PR without --draft."
	fi
}

check_ready() {
	local command="$1" args="$2" cwd="$3"
	local repo number pr key head

	grep -qE '(^|[[:space:]])--undo([[:space:]]|$)' <<<"$args" && return 0
	grep -qE "mark-reviewed\.sh[^;|]*&&[[:space:]]*gh +pr +ready" <<<"$command" && return 0

	repo=$(grep -oE '(-R|--repo)[ =]+[^ ]+' <<<"$args" | sed -E 's/^(-R|--repo)[ =]+//' | head -n 1 || true)
	number=$(grep -oE '(^|[[:space:]])[0-9]+([[:space:]]|$)' <<<"$args" | tr -d '[:space:]' | head -n 1 || true)

	pr=$(cd "$cwd" && gh pr view ${number:+"$number"} ${repo:+-R "$repo"} \
		--json headRefOid,url --jq '[.headRefOid, .url] | @tsv' 2>/dev/null) ||
		deny "pr-draft-gate could not look up the PR to check its self-review marker. Pass the PR number and -R <owner/repo>, or run from the PR branch."
	head=${pr%%$'\t'*}
	if [[ -z "$repo" ]]; then
		# https://github.com/<owner>/<repo>/pull/<n>
		repo=$(sed -E 's#^https://[^/]+/([^/]+/[^/]+)/pull/.*#\1#' <<<"${pr#*$'\t'}")
	fi
	key=$(tr '[:upper:]' '[:lower:]' <<<"${repo/\//-}")

	if [[ ! -e "$PR_SELF_REVIEW_DIR/$key-$head" ]]; then
		deny "PR head ${head:0:12} of $repo has no self-review marker. Follow the create-pr skill step 4 (/simplify, then /code-review high --fix until READY), push, then run ~/.claude/skills/create-pr/scripts/mark-reviewed.sh $repo <pr> && gh pr ready <pr> -R $repo."
	fi
}

main() {
	local input command cwd
	input=$(cat)
	command=$(jq -r '.tool_input.command // ""' <<<"$input")
	cwd=$(jq -r '.cwd // empty' <<<"$input")
	cwd=${cwd:-$PWD}

	if grep -qE "${CMD_START}gh +pr +create" <<<"$command"; then
		check_create "$command" "$(gh_pr_args "$command" create)" "$cwd"
	fi
	if grep -qE "${CMD_START}gh +pr +ready" <<<"$command"; then
		check_ready "$command" "$(gh_pr_args "$command" ready)" "$cwd"
	fi
}

main
