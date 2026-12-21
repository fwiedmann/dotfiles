---
name: review-gate
description: Review gate before merging an agent worktree branch. Opens the user's Neovim review tab in Rex and handles review rounds. Use when work in an agent worktree is ready to merge, or when a message reads "Review round N for <branch>" or "Review approved for <branch>".
---

# Review gate

The user reviews every worktree branch in Neovim (diffview) before it is merged. Comments arrive as one typed line in your pane, pointing at a Markdown file. The branch merges only after an approval line.

The flow needs Rex: `REX_BLOCK` set and `review-open` on `PATH`. Without them, show the diff summary in chat and ask the user to approve the merge instead.

## Ready for review

1. Commit every change in the worktree. The review diff hides untracked files, so uncommitted new files stay invisible, and approval is refused while the worktree is dirty.
2. Check the branch carries its review context; set what is missing:
   ```sh
   git config branch.<branch>.reviewBase <branch the worktree was created from>
   git config branch.<branch>.reviewAgent "$REX_BLOCK"
   ```
3. Run `review-open <worktree>`. It opens the tab `Review: <branch>`, or focuses it when it is already open.
4. Tell the user the review is open, with a short summary of the changes, and stop. The branch is unmerged until approval.

## "Review round N for <branch> (<worktree>): address the comments in <file>"

1. Read the file. Each numbered comment is anchored to `path:line`; `[base]` marks a line of the base revision.
2. Handle every comment: change the code, or answer it when it is a question. Commit the changes in the worktree.
3. Reply with one line per comment number: what changed, or the answer. The review tab stays open; the user refreshes diffview with `R` in its file panel.

## "Review approved for <branch> (<worktree>) at <sha>"

1. Immediately before merging, check that the approval still matches the branch:
   ```sh
   git -C <worktree> rev-parse HEAD     # must print <sha>
   git -C <worktree> status --porcelain # must print nothing
   ```
   If either check fails, or the line has no `at <sha>`, do not merge. Tell the user what differs and ask for a new review (`review-open <worktree>`).
2. Merge exactly `<sha>` into the original checkout's branch, remove the worktree and delete the branch, per the Git workflow in your instructions. Deleting the branch also drops its review config. Only you merge and clean up; the review tab closes itself.
