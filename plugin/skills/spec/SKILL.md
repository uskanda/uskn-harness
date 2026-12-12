---
name: spec
description: Plan a change before building it. Turns an idea into one decision table of the owner's decisions, each with a recommendation and a tier, for the owner to approve with /ok. Use when the user runs /spec or asks to plan a feature or change.
argument-hint: "[--grill] <idea>"
---

# /spec

Plan the change in `$ARGUMENTS` and end with one decision table the owner approves with `/ok`.
If the arguments start with `--grill`, interview the owner first (see "Interview").

## Before the table

1. Read the repository's `AGENTS.md` and `README.md`.
2. If `AGENTS.md` has a line `Planning convention: <name>`, the repository plans its own way. Follow that
   convention: write its artifacts in its places and formats, and skip the folder rules below. Still show the
   owner a recommendation for every decision that is theirs.
3. Investigate the code enough to know what must be decided. Decide everything that is not the owner's to decide
   yourself, and do not list it.

A decision is the owner's when it changes what users see, the product's direction, cost, or anything that cannot
be undone, or when only the owner knows the facts it rests on.

## The table

Write a verdict line first, then the table:

```markdown
判定：小さな変更。所有者の決定が2つで、戻せない影響が無い

| 番号 | 決定 | 推奨 | 段 | 参照 |
|---|---|---|---|---|
| Q1 | <what to decide> | <your recommendation and why, briefly> | 経緯 |  |
| Q2 | <what to decide> | <recommendation> | 振る舞い | <test name> |
| Q3 | <what to decide> | <recommendation> | 不変条件 | INV-01 |
```

- The verdict line starts with `判定：` and states the size of the change and why. The change is large when the
  table holds five or more owner decisions or any irreversible effect; otherwise it is small. The owner can
  override the verdict.
- Number rows `Q1`, `Q2`, ... and keep the numbers across revisions of the same plan.
- 段 is one of `不変条件`, `振る舞い`, `経緯`. Default to `経緯`. Promote a row only when later work must keep the
  decision: `振る舞い` names the acceptance test that will hold it in 参照, `不変条件` names its `INV-xx`.
- 参照 holds one reference and nothing else, because a check reads the cell. A `振る舞い` row holds one test name;
  a decision that two tests hold becomes two rows, or names the one test that decides it. A `不変条件` row holds
  the bare number, such as `INV-01`, with no test name and no note; the test that carries the number goes in the
  list of acceptance tests.
- Recommend the interview (`/spec --grill`) when the change is large.

## What the owner reads

Show these three things, and nothing longer:

1. The README diff (for a change to a skill, the diff of the skill's text).
2. The names of the acceptance tests to write.
3. The decision table.

## Where the table goes

- Small change: keep the table for the commit message or the pull request body.
- Large change: write `plans/<name>/decisions.md`. Working notes may sit beside it in the same folder.
  The plan ends when its folder moves to `plans/done/`; from then on `make verify` checks that every test and
  `INV-xx` the table names exists.

Then stop and wait for `/ok`. Do not start building before it.

## Interview

With `--grill`, interview the owner before writing the table. Use the `grilling` skill: the external skill from
`mattpocock/skills`, which `uskn-harness install` puts in the user layer at the commit pinned in the harness's
`versions.txt`. If it is not available, say so and ask the owner to run `uskn-harness install`; do not interview
from memory.

While following it, keep these rules of this harness:

- Number the questions `Q1`, `Q2`, ... continuously across rounds; never restart the numbering. The table's rows
  keep the numbers the questions had.
- Ask only what is the owner's to decide (see "Before the table"), each with your recommendation.
- When the answers settle the decisions, write the table as above, with the decided content in 推奨.
