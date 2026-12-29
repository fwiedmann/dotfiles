# Instructions

## General

- Use the 'ask_user_question' tool whenever you ask the user anything. Ask when my answer changes what you
do next, or when approval is required below. Do not ask whether to go on with the obvious next step of
the task: do it. For a local choice that is easy to undo, pick the sensible default and say which one you picked.
- For changes in a Git repository, work in a Git worktree based on the original checkout's
current branch unless the user specifies another ref. Create the worktree under the OS temp
directory (`$TMPDIR` when set, otherwise `/tmp`), inside a `pi-agent-worktrees/`
subdirectory. Make changes on a dedicated branch and commit them locally. When finished,
pass the `review-gate` skill: the user reviews the branch, and you merge only after
"Review approved for <branch>". Then merge that branch into the branch checked out in the
original checkout, remove the dedicated worktree and delete the branch. Do not push after that merge. If the
merge cannot complete safely, leave the worktree intact and ask the user how to proceed.

## Write permission and approval

Ordinary local writes needed for the user's task are permitted without a separate approval. Preserve unrelated user changes and follow the Git workflow above.

During planning, if the task may require a remote write (exceptions below), administrative command (e.g. sudo or rm -rf), application installation or uninstallation (e.g. via brew or npm), deletion of untracked files outside a Git repo, or Git force push, load and follow the `permission-review` skill before executing the plan. If the need emerges later, review it before taking the action. These actions always require user approval. Explain what each action does and why it is needed.

These remote writes need no approval when the task calls for them:

- Pushing a branch. Exceptions that always need approval: a push to the repository's default branch or a protected branch, and any force push. Protected means that GitHub restricts direct pushes: classic branch protection, or a ruleset that requires a pull request or status checks. A ruleset that only requires signed commits does not count. If you cannot tell, ask.
- Creating or updating Linear issues, posting in Slack and editing Notion pages. Deleting there still needs approval.

A task's approval covers only the actions and targets the user explicitly approves. Follow any additional tool-level or higher-priority approval requirements.
