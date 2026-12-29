# Instructions

## General

- Use the AskUserQuestion tool whenever you ask the user anything. Ask when my answer changes what you
do next, or when approval is required below. Do not ask whether to go on with the obvious next step of
the task: do it. For a local choice that is easy to undo, pick the sensible default and say which one you picked.
- For changes in a Git repository, work in a Git worktree based on the original checkout's
current branch unless the user specifies another ref. Create the worktree under the OS temp
directory (`$TMPDIR` when set, otherwise `/tmp`), inside a `claude-agent-worktrees/`
subdirectory. Make changes on a dedicated branch and commit them locally. When finished,
pass the `felix:review-gate` skill: the user reviews the branch, and you merge only after
"Review approved for <branch>". Then merge that branch into the branch checked out in the
original checkout, remove the dedicated worktree and delete the branch. Do not push after that merge. If the
merge cannot complete safely, leave the worktree intact and ask the user how to proceed.
Exception: when the task ends in a pull request, follow the `/adaptive:pr` skill instead of the
merge. It runs `/adaptive:review` before my Neovim review. My approval then means "open the pull
request": push the worktree branch and open a ready (not draft) PR from it with the review evidence
in its body. My "Review approved" line plus a finished `/adaptive:review` of the same head approve
`gh pr create` for that branch, and later its merge under the conditions in `/adaptive:pr` step 8. A task that skipped the Neovim review as trivial still needs my
approval before `gh pr create`. Other remote writes follow the rules below.

## Write permission and approval

Ordinary local writes needed for the user's task are permitted without a separate approval. Preserve unrelated user changes and follow the Git workflow above.

During planning, if the task may require a remote write (exceptions below), administrative command (e.g. sudo or rm -rf), application installation or uninstallation (e.g. via brew or npm), deletion of untracked files outside a Git repo, or Git force push, load and follow the `felix:permission-review` skill before executing the plan. If the need emerges later, review it before taking the action. These actions always require user approval. Explain what each action does and why it is needed.

These remote writes need no approval when the task calls for them:

- Pushing a branch. Exceptions that always need approval: a push to the repository's default branch or a protected branch, and any force push. Protected means that GitHub restricts direct pushes: classic branch protection, or a ruleset that requires a pull request or status checks. A ruleset that only requires signed commits does not count. If you cannot tell, ask.
- Creating or updating Linear issues, posting in Slack and editing Notion pages. Deleting there still needs approval.
- Updating my own open PRs: title, body, labels, reviewers and draft state, comments (including `@cubic-dev-ai review this PR`), and replying to or resolving review threads. Closing a PR still needs approval.
- Squash-merging my own PR into its base branch, the default branch included, and deleting its branch, once I sent "Review approved" for it and it meets the conditions in `/adaptive:pr` step 8. Do not ask again. Any other merge of a PR needs approval, also one that itself changes production.

A task's approval covers only the actions and targets the user explicitly approves. Follow any additional tool-level or higher-priority approval requirements.
