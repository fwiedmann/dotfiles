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
approval before `gh pr create`. Pushes follow the push rule below; any other remote write still
needs `felix:permission-review`.

## Write permission and approval

Ordinary local writes needed for the user's task are permitted without a separate approval. Preserve unrelated user changes and follow the Git workflow above.

During planning, if the task may require a remote write (for pushes, see below), administrative command (e.g. sudo or rm -rf), application installation or uninstallation (e.g. via brew or npm), deletion of untracked files outside a Git repo, or Git force push, load and follow the `felix:permission-review` skill before executing the plan. If the need emerges later, review it before taking the action. These actions always require user approval. Explain what each action does and why it is needed.

Pushing a branch needs no approval when the task calls for it. Always ask before pushing to the repository's default branch or a protected branch, and before any force push. If you cannot tell whether a branch is protected, ask.

A task's approval covers only the actions and targets the user explicitly approves. Follow any additional tool-level or higher-priority approval requirements.
