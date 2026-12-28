---
name: create-pr
description: Review a branch locally (the user's Neovim review, then /simplify and /work:code-review), then open the pull request ready, not draft, with the review evidence in its body, and run the cubic loop. USE WHEN creating a PR, opening a PR, shipping a branch, finishing a feature, marking a PR ready for review, or starting the cubic review loop. The reviews run before the PR exists because cubic-dev-ai reviews a ready PR within minutes and again on every push.
---

# Create PR (local review first, then a ready PR)

cubic-dev-ai reviews a ready PR within minutes and again on every push. So every review of ours runs
locally, on the worktree branch, before the PR exists: the user's Neovim review, then `/simplify`
and `/work:code-review`. The PR opens ready, never as a draft, and cubic sees a branch that is already
clean. `~/.claude/hooks/pr-draft-gate.sh` refuses a ready `gh pr create` until the local HEAD
carries the self-review marker from step 5.

Do not open a draft PR to review on. Do not run `/work:code-review` against an open PR in this flow.

## 1. Scope

```bash
BASE=$(git symbolic-ref refs/remotes/origin/HEAD | sed 's@^refs/remotes/origin/@@')
git status
git diff "origin/$BASE"...HEAD --stat
```

On the default branch: create the Linear issue branch first (`work:linear-ticket` skill).

Check my other open PRs in the same repo for the same files:
`gh pr list --author @me --json number,files -q '.[] | select(any(.files[]; .path == "<file>")) | .number'`.
An overlap gets one of two outcomes before step 6: fold the change into one PR, or write the merge
order and the text the second PR keeps under Merge Danger. Example: three
parallel PRs rewrote the same refusal constants, and the reviewer had to pick the order.

## 2. Repo checks

If the repo ships its own `create-pr` skill or a quality-conventions file, run its check steps
(build, lint, typecheck, tests, pattern audit), but never its PR-creation steps. Otherwise run the
repo's lint and test commands. All green before step 3. Skip any step in the repo skill that asks
me a question.

## 3. The user's Neovim review

Decide whether the change needs the user's review. Skip it only for trivial changes: copy or locale
strings, static text or styling with no logic, docs, config or version bumps, a one-line fix.
Everything with logic gets the review. When in doubt, review.

To review: commit everything, then follow the `felix:review-gate` skill's "Ready for review" steps and
stop. Handle each "Review round N" line as that skill says. Here "Review approved for <branch>"
means **ready for code review**: run the approval checks from `felix:review-gate`, do not merge, and go
to step 4 on the same worktree branch.

## 4. Code review

Skip this step when the diff only changes user-facing copy (locale strings, static text or styling
in a view) and adds no logic. Write "Code review: skipped, copy-only change" under Evidence and go
to step 5.

Before any pass, check the diff against two rules yourself. `/work:code-review` reads the diff;
both rules need the code around it.

1. **Match your neighbors.** For each call or behavior the diff adds, find where the codebase
   already does the same thing. Handle failures, edge cases and inputs the way those siblings do.
   A difference from the siblings needs a reason.
2. **Own what your change makes reachable.** A known bug becomes in scope once the diff opens a
   new path into it. Fix it in this PR instead of noting it as "left unchanged".

Example: one new `signUrl` call was left uncaught while its siblings
caught the error and dropped the field (rule 1). An old `&&`-for-`||` status check was noted and
skipped, though the PR's signed URLs made the transcoder's 4xx reachable (rule 2). The reviewer
caught both.

Then run the passes in this order, on the local branch against `origin/$BASE`. Nothing is pushed yet.

1. `/simplify` on the branch diff, once. Re-run the checks from step 2, commit.
   Simplify changes code but does not hunt bugs, so it runs before the pass that does,
   and `/work:code-review` sees the simplified code.
2. `/work:code-review high --fix` on the branch diff (`since origin/$BASE`). Fix every confirmed
   finding, re-run the checks from step 2 that the fixes touch, commit.
3. Repeat pass 2 only, not `/simplify`, until a pass returns READY (no MAJOR or MEDIUM finding).
   Two passes is the usual ceiling; if a third still finds something, the design is the problem:
   stop and report.

**Major fixes go back to the user.** A fix that changes design or behavior (new or removed code
path, changed public interface, changed data written, a rewrite of more than a few lines) needs a
new Neovim review before the PR: run `review-open <worktree>`, tell the user which commits are new
(`:ReviewSinceLast`), and wait for the next "Review approved" line. Then re-run pass 2 once on the
approved head. Small fixes (a missing guard, an error path matching its siblings, a test) do not
need a new round.

Keep notes for the PR body as you go: each `/work:code-review` pass with its verdict line, and each
finding with its severity, one sentence, and fixed (commit SHA) or declined (reason).

## 5. Mark reviewed, push

```bash
git push -u origin "$(git branch --show-current)"
${CLAUDE_SKILL_DIR}/scripts/mark-reviewed.sh <owner/repo>
```

Pushing this branch needs no approval (see the push rule in `~/.claude/CLAUDE.md`). The user's
"Review approved" line plus the READY verdict on this head are the approval for step 6. A change
that skipped step 3 needs the user's approval before step 6.

`mark-reviewed.sh` without a PR number marks the local HEAD; it fails when the HEAD is not pushed to
its upstream. The marker is per commit: a commit after the review needs a new `/work:code-review` pass,
not a new marker.

## 6. Open the PR, ready

```bash
gh pr create --base "$BASE" --title "<conventional title, ticket id>" --body-file <file>
```

No `--draft`. If the repo has a PR template (`.github/pull_request_template.md`), fill that.
Otherwise write the body in this template; never freehand:

```markdown
Related: [<TICKET-ID>](<linear url>)

## Context

<What exists today, for a reader who has not seen the code: files, services, linked PRs.>

## Problem

<What is wrong or missing, with one concrete example: a log line, a plan diff, a failing run.>

## Change

- <What this PR changes, one bullet per decision, with the why where it is not obvious.>
- <What it deliberately leaves unchanged.>

## Evidence

- <Checks run and their result: tests, lint, typecheck, plan, manual run.>

### Review

- **Code review**: READY at `<short sha>`, <n> passes of `/work:code-review high`, after one `/simplify` pass.
  - Pass 1: NEEDS FIXES. MEDIUM: <one sentence>. Fixed in `<sha>`.
  - Pass 2: READY. MINOR: <one sentence>. Declined: <reason>.

## Merge Danger

<Low / Medium / High, and why: what breaks if this is wrong, merge order with other PRs, rollout steps.>
```

In Review, list every MAJOR and MEDIUM finding and every declined finding; one line each. Say so
when the review was a light pass. Then run `felix:unslop` on the body before `gh pr create`.

After every later fix push (step 7): re-read the PR body against the new diff and fix each sentence
the code no longer matches (`gh pr edit <n> --body-file <file>`). The approval covers the body.
Example: the body still said the own-draft exception was gone after a commit had
brought it back under four conditions.

Once the PR is open, the worktree branch is the PR branch: do not merge it into the original
checkout. Remove the worktree after the PR is merged or when the user says so.

## 7. Cubic loop

Each push to a ready PR buys one cubic re-review. So per round:

1. Wait for the cubic review to land with `scripts/cubic-wait.sh` (see Waiting for cubic).
2. Triage every thread first against the blocking bar
   below: fix, or decline with a one-line reply that names the reason, then resolve that
   thread (see Resolving a declined thread).
3. Commit all fixes, push once.

`reviewDecision == APPROVED` from cubic ends the loop. Do not run `/simplify` in this loop: its
changes sit below the blocking bar, and each push buys another cubic round.

### Waiting for cubic

Hand-rolled watchers that gated on other CI or looped silently stalled 10-30 min after cubic
had reviewed. Use `${CLAUDE_SKILL_DIR}/scripts/cubic-wait.sh`, never a hand-rolled watcher:

1. Foreground: `cubic-wait.sh --once <owner/repo> <pr> [<owner/repo> <pr> ...]`. Exit 0 = done.
2. Not done: the same command without `--once`, as a background Bash command. Read its output when notified.
3. Done = cubic's review on the current head oid (or `skipped`). Other CI never gates.
4. The watch prints one line per PR per poll. Silence, or the user saying cubic finished: run `--once` at once.

### Blocking bar

Each fix buys another cubic round, so fix only a finding that plausibly causes one of these:

- incorrect behavior
- a security or data-handling problem
- an outage or operational incident
- a maintainability regression that a senior reviewer blocks the PR for

Decline every other finding: nitpicks, comment wording and typos, formatting preferences,
optional refactors, and alternative approaches that are not clearly better. A declined thread
needs a reply and a resolve, not a commit. A round with only declines ends without a push; a reply alone
does not make cubic decide again, so post `@cubic-dev-ai review this PR` to get a fresh
approval decision. Then run `cubic-wait.sh` as usual: it waits for a cubic review newer than that comment.

### Resolving a declined thread

Many repos require resolved review threads before merge. An open declined thread
blocks `gh pr merge` even after an approval. Resolve each
declined thread right after the reply:

```bash
gh api graphql -f query='query{repository(owner:"<owner>",name:"<repo>"){pullRequest(number:<pr>){
  reviewThreads(first:50){nodes{id isResolved comments(first:1){nodes{author{login} body}}}}}}}'
gh api graphql -f query='mutation{resolveReviewThread(input:{threadId:"<thread-id>"}){thread{isResolved}}}'
```

Resolve only threads you declined or fixed. Leave a human reviewer's open question to them.
