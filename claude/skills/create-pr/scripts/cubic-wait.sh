#!/usr/bin/env bash
set -euo pipefail

# Watches cubic-dev-ai reviews on one or more PRs and exits as soon as every PR
# is resolved. Only cubic gates the exit; other CI checks are reported, never awaited.
#
# Per poll, per PR: re-read the head oid, then decide cubic's state for THAT head:
#   reviewed  a cubic-dev-ai review on head, submitted after the latest
#             `@cubic-dev-ai review` request comment if there is one
#   skipped   the cubic check run on head is SKIPPED/NEUTRAL (or says skipping / flex
#             budget) and no review exists: no review is coming
#   pending   anything else
#
# Exit codes: 0 all resolved, 1 gh/GraphQL error, 2 timeout,
#             3 --once with unresolved PRs, 64 bad arguments.

readonly DEFAULT_INTERVAL=30
readonly DEFAULT_TIMEOUT=1200
readonly CUBIC_LOGIN="cubic-dev-ai"
readonly EXIT_ERROR=1
readonly EXIT_TIMEOUT=2
readonly EXIT_NOT_RESOLVED=3
readonly EXIT_USAGE=64
readonly SHORT_OID_LEN=7

# Body lines that carry cubic's verdict.
readonly ISSUES_REGEX='([0-9]+|no) issues? found|0 issues|issues were addressed|Auto-approval blocked by [0-9]+ unresolved'
# PR comment that asks cubic for a re-review.
readonly REREVIEW_REGEX='@cubic-dev-ai review'
# Check-run text that says cubic did not run on this commit. A merge-only commit
# gets "AI review not needed for merge commit" and a success conclusion, no review.
readonly SKIP_REGEX='skipping|skipped|flex budget|review not needed'

usage() {
  echo "Usage: cubic-wait.sh [--once] [--timeout SECONDS] [--interval SECONDS] <owner/repo> <pr> [<owner/repo> <pr> ...]"
  echo "Defaults: interval ${DEFAULT_INTERVAL}s, timeout ${DEFAULT_TIMEOUT}s."
  echo "Exit: 0 all resolved, 1 gh error, 2 timeout, 3 --once and not all resolved."
}

# Prints "msg" on stderr and exits 1. Args: message.
fail() {
  local message="${1}"
  printf '%s cubic-wait: ERROR: %s\n' "$(date +%H:%M:%S)" "$message" >&2
  exit "$EXIT_ERROR"
}

# Prints "msg" plus usage on stderr and exits 64. Args: message.
bad_args() {
  local message="${1}"
  printf 'cubic-wait: %s\n' "$message" >&2
  usage >&2
  exit "$EXIT_USAGE"
}

# Per-PR state, parallel indexed arrays (bash 3.2 on macOS has no associative arrays).
repos=()
prs=()
resolved=()
last_lines=()

# Fills the globals below from one poll of PR index ${1} and prints its status line.
#   POLL_RESOLVED  1 when cubic reviewed or skipped this head, else 0
poll_pr() {
  local idx="${1}"
  local repo="${repos[$idx]}"
  local pr="${prs[$idx]}"
  local owner="${repo%%/*}"
  local name="${repo##*/}"

  # Head oid, decision and reviews in one call, so the reviews match the head we report.
  local pr_json
  pr_json=$(gh pr view "$pr" --repo "$repo" --json headRefOid,reviewDecision,url,reviews,comments) ||
    fail "gh pr view ${repo}#${pr} failed"

  local head decision url
  head=$(jq -r '.headRefOid' <<<"$pr_json")
  decision=$(jq -r '.reviewDecision' <<<"$pr_json")
  url=$(jq -r '.url' <<<"$pr_json")
  [[ -n "$decision" ]] || decision="NONE"

  # Latest re-review request comment; empty when none. A review only counts if it came after it,
  # otherwise cubic's old review on an unchanged head would end the wait before the re-review.
  local since
  since=$(jq -r --arg re "$REREVIEW_REGEX" \
    '[.comments[] | select(.body | test($re; "i")) | .createdAt] | max // ""' <<<"$pr_json")

  # Last cubic review on exactly this head (and newer than the request), as {state, body}; empty when none.
  local review
  review=$(jq -c --arg head "$head" --arg login "$CUBIC_LOGIN" --arg since "$since" \
    '[.reviews[] | select(.author.login == $login and .commit.oid == $head and ($since == "" or .submittedAt > $since))] | last // empty' \
    <<<"$pr_json")

  # Check runs on this head: cubic's own run plus the informational CI tally.
  local checks_json
  checks_json=$(gh api "repos/${repo}/commits/${head}/check-runs?per_page=100") ||
    fail "gh api check-runs ${repo}@${head} failed"

  local cubic_check ci_running ci_failed
  cubic_check=$(jq -c '[.check_runs[] | select(.name | test("^cubic"; "i"))] | first // empty' <<<"$checks_json")
  ci_running=$(jq '[.check_runs[] | select((.name | test("^cubic"; "i") | not) and .status != "completed")] | length' <<<"$checks_json")
  ci_failed=$(jq '[.check_runs[] | select((.name | test("^cubic"; "i") | not) and (.conclusion | IN("failure", "timed_out", "cancelled", "action_required")))] | length' <<<"$checks_json")

  # Unresolved review threads. Literals are interpolated; gh api graphql -f is a plain string.
  local query threads_json unresolved
  query="query { repository(owner:\"${owner}\", name:\"${name}\") { pullRequest(number:${pr}) { reviewThreads(first:100) { nodes { isResolved } } } } }"
  threads_json=$(gh api graphql -f query="$query") ||
    fail "gh api graphql reviewThreads ${repo}#${pr} failed"
  unresolved=$(jq '[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved | not)] | length' <<<"$threads_json")

  # Decide cubic's state for this head only.
  local state="pending" review_state="" issues=""
  local skip_text conclusion
  if [[ -n "$review" ]]; then
    state="reviewed"
    review_state=$(jq -r '.state' <<<"$review")
    issues=$(jq -r --arg re "$ISSUES_REGEX" \
      '.body | split("\n") | map(gsub("[*]"; "") | select(test($re; "i"))) | join("; ") | .[0:200]' <<<"$review")
  elif [[ -n "$cubic_check" ]]; then
    conclusion=$(jq -r '.conclusion // ""' <<<"$cubic_check")
    skip_text=$(jq -r '"\(.output.title // "") \(.output.summary // "")"' <<<"$cubic_check")
    if [[ "$(jq -r '.status' <<<"$cubic_check")" == "completed" ]]; then
      if [[ "$conclusion" == "skipped" || "$conclusion" == "neutral" ]] ||
        grep -Eiq "$SKIP_REGEX" <<<"$skip_text"; then
        state="skipped"
        issues=$(tr '\n' ' ' <<<"$skip_text" | cut -c1-200)
      fi
    fi
  fi

  # Status line: always printed, one per PR per poll.
  local cubic_field="$state"
  [[ -z "$review_state" ]] || cubic_field="${state}(${review_state})"

  local line
  line="${repo}#${pr} head=${head:0:$SHORT_OID_LEN} cubic=${cubic_field} decision=${decision} unresolved=${unresolved} ci=running:${ci_running} failed:${ci_failed}"
  last_lines[idx]="$line"
  printf '%s %s\n' "$(date +%H:%M:%S)" "$line"

  POLL_RESOLVED=0
  if [[ "$state" == "pending" ]]; then
    return 0
  fi

  POLL_RESOLVED=1

  # Summary block, printed the moment this PR resolves.
  printf '\n== %s#%s ==\n' "$repo" "$pr"
  printf 'state:      %s\n' "$cubic_field"
  printf 'head:       %s\n' "${head:0:$SHORT_OID_LEN}"
  printf 'decision:   %s\n' "$decision"
  printf 'issues:     %s\n' "${issues:-none reported}"
  printf 'unresolved: %s\n' "$unresolved"
  printf 'url:        %s\n\n' "$url"
}

once=0
timeout="$DEFAULT_TIMEOUT"
interval="$DEFAULT_INTERVAL"
positional=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --once)
      once=1
      shift
      ;;
    --timeout | --interval)
      [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || bad_args "$1 needs a whole number of seconds"
      if [[ "$1" == "--timeout" ]]; then
        timeout="$2"
      else
        interval="$2"
      fi
      shift 2
      ;;
    *)
      positional+=("$1")
      shift
      ;;
  esac
done

[[ ${#positional[@]} -gt 0 ]] || bad_args "no PRs given"
[[ $((${#positional[@]} % 2)) -eq 0 ]] || bad_args "expected <owner/repo> <pr> pairs, got an odd number of arguments"

for ((i = 0; i < ${#positional[@]}; i += 2)); do
  repo_arg="${positional[$i]}"
  pr_arg="${positional[$((i + 1))]}"
  [[ "$repo_arg" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || bad_args "not an owner/repo: ${repo_arg}"
  [[ "$pr_arg" =~ ^[0-9]+$ ]] || bad_args "not a PR number: ${pr_arg}"
  repos+=("$repo_arg")
  prs+=("$pr_arg")
  resolved+=(0)
  last_lines+=("")
done

start=$SECONDS
POLL_RESOLVED=0

while true; do
  all_resolved=1

  for idx in "${!repos[@]}"; do
    # A resolved PR is not re-polled; its last line is repeated so every poll shows every PR.
    if [[ "${resolved[$idx]}" -eq 1 ]]; then
      printf '%s %s\n' "$(date +%H:%M:%S)" "${last_lines[$idx]}"
      continue
    fi

    poll_pr "$idx"
    resolved[idx]="$POLL_RESOLVED"
    if [[ "$POLL_RESOLVED" -eq 0 ]]; then
      all_resolved=0
    fi
  done

  if [[ "$all_resolved" -eq 1 ]]; then
    exit 0
  fi

  if [[ "$once" -eq 1 ]]; then
    exit "$EXIT_NOT_RESOLVED"
  fi

  elapsed=$((SECONDS - start))
  if [[ "$elapsed" -ge "$timeout" ]]; then
    printf '%s cubic-wait: TIMEOUT after %ss, unresolved PRs:\n' "$(date +%H:%M:%S)" "$elapsed" >&2
    for idx in "${!repos[@]}"; do
      if [[ "${resolved[$idx]}" -eq 0 ]]; then
        printf '  %s\n' "${last_lines[$idx]}" >&2
      fi
    done
    exit "$EXIT_TIMEOUT"
  fi

  # Never sleep past the deadline.
  remaining=$((timeout - elapsed))
  sleep "$((interval < remaining ? interval : remaining))"
done
