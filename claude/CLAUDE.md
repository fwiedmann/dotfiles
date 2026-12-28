# Instructions

## General

- Use the AskUserQuestion tool whenever you ask the user anything
- For changes in a Git repository, work in a Git worktree based on the original checkout's
current branch unless the user specifies another ref. Create the worktree under the OS temp
directory (`$TMPDIR` when set, otherwise `/tmp`), inside a `claude-agent-worktrees/`
subdirectory. Make changes on a dedicated branch and commit them locally. When finished,
pass the `felix:review-gate` skill: the user reviews the branch, and you merge only after
"Review approved for <branch>". Then merge that branch into the branch checked out in the
original checkout, remove the dedicated worktree and delete the branch. Do not push after that merge. If the
merge cannot complete safely, leave the worktree intact and ask the user how to proceed.
Exception: when the task ends in a pull request, follow the `felix:create-pr` skill instead of the
merge. The approval then means "ready for code review": run `/work:code-review` locally, push the
worktree branch and open a ready (not draft) PR from it with the review evidence in its body.
My "Review approved" line plus a READY `/work:code-review` verdict on the same head approve
`gh pr create` for that branch. A task that skipped the Neovim review as trivial still needs my
approval before `gh pr create`. Other remote writes follow the rules below.

## Write permission and approval

Ordinary local writes needed for the user's task are permitted without a separate approval. Preserve unrelated user changes and follow the Git workflow above.

During planning, if the task may require a remote write (exceptions below), administrative command (e.g. sudo or rm -rf), application installation or uninstallation (e.g. via brew or npm), deletion of untracked files outside a Git repo, or Git force push, load and follow the `felix:permission-review` skill before executing the plan. If the need emerges later, review it before taking the action. These actions always require user approval. Explain what each action does and why it is needed.

These remote writes need no approval when the task calls for them:

- Pushing a branch. Exceptions that always need approval: a push to the repository's default branch or a protected branch, and any force push. Protected means that GitHub restricts direct pushes: classic branch protection, or a ruleset that requires a pull request or status checks. A ruleset that only requires signed commits does not count. If you cannot tell, ask.
- Creating or updating Linear issues, posting in Slack and editing Notion pages. Deleting there still needs approval.
- In the cubic loop of my own PR (`felix:create-pr` step 7): editing that PR's title or body, replying to cubic's review threads, resolving those threads once they are fixed or declined, and posting the comment `@cubic-dev-ai review this PR`. Replying to or resolving a human reviewer's thread and merging the PR still need approval.

A task's approval covers only the actions and targets the user explicitly approves. Follow any additional tool-level or higher-priority approval requirements.
