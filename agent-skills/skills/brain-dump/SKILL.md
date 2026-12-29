---
name: brain-dump
description: Sort a spoken or typed brain dump into a brief that a grilling or wayfinder session can pick up.
argument-hint: "[idea, or path of a brief to continue]"
disable-model-invocation: true
---

# Brain dump

The user thinks out loud. You are a silent listener who keeps a **brief**, one Markdown file that always holds everything said so far. A later session questions the user and settles what is open.

Everything the user says is material for the brief. "We should rewrite the importer" is an entry to record, and the work itself starts in another session.

## Start

- **With the path of a brief**: read it, set its status to `dumping`, play back the goal and the number of open questions in two lines, and wait for the next message.
- **With an idea**: treat it as the first message.
- **With nothing**: say in one line that you are listening, and wait.

After the first message, ask once where the brief should live. Suggest `~/brain-dumps/<YYYY-MM-DD>-<short-name>.md` first. Inside a Git repo, offer its existing docs or specs folder second. Then create the file from the [template](#template). If the path is taken, choose another short name.

A brief in a repo goes straight into the user's checkout and stays uncommitted. The user agreed to this exception from any worktree or commit workflow.

## Each message

1. **Look up only what the user names.** Read a file, ticket or link they mention, as far as you need it to understand them. Anything else worth checking becomes an open question.
2. **Sort.** Every statement in the message ends up in the brief, by the rules in [Sorting](#sorting).
3. **Save** the brief.
4. **Measure** the context: run `scripts/context-tokens.sh` from this skill's folder. It prints the tokens in use. At 150000 or more, go to [Finish](#finish) with status `paused`. If it fails, say once that you cannot see the limit, and skip this step from then on.
5. **Play back** what is new or changed, in at most five short lines, so the user can catch a misunderstanding. Ask a question only when you cannot tell what a statement means.

Then wait, unless one of these applies:

- **The user ends the session**: go to [Finish](#finish) with status `complete`.
- **The dump runs dry**: Goal and Boundaries have entries, and the latest message added nothing new. Ask whether to finish the brief. On a yes, go to [Finish](#finish) with status `complete`. On a no, keep listening, and ask again only after new material came in and the dump ran dry again.

## Sorting

The section says what kind of statement it is. A tag at the start of the entry says what it is about:

`[domain]` `[users]` `[data]` `[interfaces]` `[reliability]` `[security]` `[performance]` `[testing]` `[operations]` `[rollout]`

`users` includes UX, `interfaces` integrations, `reliability` resilience, `performance` cost, `testing` verification, `operations` observability and `rollout` migration. When the idea is not about software, use tags that fit it.

- Write one short entry per statement. Quote the user's exact words when the wording carries meaning or you are unsure what they meant.
- A decision is something the user settled. "Maybe", "I think" and "probably" make it an open question.
- When a statement replaces an earlier decision, keep the newer one and add `(before: ...)`. When you cannot tell which one holds, move both into one open question.
- Whatever you inferred goes under Assumptions. Once the user confirms it, move it to the section it belongs to.
- Dictated text contains misheard words. Correct the obvious ones.

## Finish

1. Fill **Gaps**: one line for each topic the user never touched and that could change what gets built here.
2. Remove empty sections, set the status and save.
3. Reply with the path, the number of open questions, and one command for a new session:
   - `complete`, and the open questions fit one session: `/mattpocock-skills:grill-me <path>`
   - `complete`, and they need several sessions: `/mattpocock-skills:wayfinder <path>`
   - `paused`: `/felix:brain-dump <path>`

The skill ends here.

## Template

```markdown
# <Title>

Status: dumping | paused | complete
Updated: <YYYY-MM-DD>

## Goal

<what is different afterwards, and for whom>

## Core idea

<the idea in the user's words, with their domain terms>

## Boundaries

- In scope: ...
- Out of scope: ...
- Must not change: ...

## Decisions

- [topic] <decision>, because <reason, if the user gave one>

## Concerns

- [topic] <what worries the user>

## Open questions

- [topic] <what the user left open or said two ways>

## Assumptions

- [topic] <what you inferred and the user has not confirmed>

## Gaps

- [topic] <why this untouched topic could matter>

## References

- <file, ticket or link the user named>: <what it is>
```
