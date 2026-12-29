---
name: review-gate
description: Review gate before merging an agent worktree branch. Opens the user's Neovim review tab in Rex and handles review rounds. Use when work in an agent worktree is ready to merge, or when a message reads "Review round N for <branch>" or "Review approved for <branch>".
---

# Review gate

The user reviews every worktree branch in Neovim (codediff) before it is merged. Comments arrive as one typed line in your pane, pointing at a Markdown file. The branch merges only after an approval line.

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

## "Review round N for <branch> (<worktree>): address the comments in <file>; write the reply JSON to <reply file>"

1. Read the file. Each numbered comment is anchored to `path:line`; `[base]` marks a line of the base revision, `(outdated)` a comment whose code moved or disappeared. A ```` ```suggestion ```` block is code the reviewer proposes.
2. Handle every comment: change the code, or answer it when it is a question. Commit the changes in the worktree.
3. Write the reply file (the path is in the message and under "Replies" in the file). The review tab imports it:
   ```json
   {
     "version": 1,
     "session": "<the 'Review session' ID from the file>",
     "replies": [
       { "id": "round<N>-comment<number>", "comment": <number>, "round": <N>, "author": "agent",
         "status": "addressed", "body": "What changed.", "fix": "<commit SHA>" },
       { "id": "round<N>-comment<number>", "comment": <number>, "round": <N>, "author": "agent",
         "status": "answered", "body": "The answer." }
     ]
   }
   ```
   One reply per comment number. `addressed` when you changed code (with the commit in `fix`), `answered` otherwise. Never mark anything resolved; only the user resolves.
4. Also reply in the pane with one line per comment number: what changed, or the answer. The review tab stays open; the user sees only the new commits with `:ReviewSinceLast` (`<leader>ri`).

## "Review approved for <branch> (<worktree>) at <sha>"

1. Immediately before merging, check that the approval still matches the branch:
   ```sh
   git -C <worktree> rev-parse HEAD     # must print <sha>
   git -C <worktree> status --porcelain # must print nothing
   ```
   If either check fails, or the line has no `at <sha>`, do not merge. Tell the user what differs and ask for a new review (`review-open <worktree>`).
2. **Branch headed for a PR** (the task ends in a pull request, or the review was opened from `/adaptive:pr`): approval means *open the pull request*. Do not merge. Continue with `/adaptive:pr` step 5 on this worktree branch. The same approval covers the merge of the PR under the conditions in its step 8. The worktree stays until the PR is merged or the user says to remove it.
3. **Otherwise**, merge exactly `<sha>` into the original checkout's branch, remove the worktree and delete the branch, per the Git workflow in your instructions. Deleting the branch also drops its review config. Only you merge and clean up; the review tab closes itself.
