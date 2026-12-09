#!/usr/bin/env bash
# Claude Code PreToolUse hook (Bash) enforcing the create-pr skill:
#   - `gh pr create` must open a draft (--draft / -d).
#   - `gh pr ready` needs the self-review marker that create-pr's mark-reviewed.sh writes for the
#     PR's current head commit: ${PR_SELF_REVIEW_DIR:-~/.claude/pr-self-review}/<owner>-<repo>-<sha>.
#     A command that runs mark-reviewed.sh and then `gh pr ready` (chained with &&) passes.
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

check_create() {
	local args="$1"
	if ! grep -qE '(^|[[:space:]])(--draft|-d)([[:space:]]|=|$)' <<<"$args"; then
		deny "Open PRs as drafts (gh pr create --draft): follow the create-pr skill, which self-reviews the draft with /simplify and /code-review before marking it ready."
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
		deny "PR head ${head:0:12} of $repo has no self-review marker. Follow the create-pr skill step 4 (/simplify, then /code-review high --fix until clean), push, then run ~/.claude/skills/create-pr/scripts/mark-reviewed.sh $repo <pr> && gh pr ready <pr> -R $repo."
	fi
}

main() {
	local input command cwd
	input=$(cat)
	command=$(jq -r '.tool_input.command // ""' <<<"$input")
	cwd=$(jq -r '.cwd // empty' <<<"$input")
	cwd=${cwd:-$PWD}

	if grep -qE "${CMD_START}gh +pr +create" <<<"$command"; then
		check_create "$(gh_pr_args "$command" create)"
	fi
	if grep -qE "${CMD_START}gh +pr +ready" <<<"$command"; then
		check_ready "$command" "$(gh_pr_args "$command" ready)" "$cwd"
	fi
}

main
