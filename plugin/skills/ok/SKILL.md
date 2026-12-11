---
name: ok
description: The owner's approval of the decision table from /spec, optionally with overrides such as "q2はB". Only the owner runs it.
argument-hint: "[overrides, e.g. q2はB]"
disable-model-invocation: true
---

# /ok

The owner approved the latest decision table from `/spec`. Overrides, if any: `$ARGUMENTS`

1. Read the overrides. `q2はB` means row Q2 is decided as B instead of the recommendation. Rows not named are
   approved as recommended. If an override is unclear, ask about that row only.
2. Update the table: in 推奨, write the decided content and whether it follows the recommendation (推奨どおり) or
   the owner's override (上書き). If an override changes a row's tier or reference, update 段 and 参照 too.
3. Write the table where it belongs: `plans/<name>/decisions.md` for a large change, otherwise keep it for the
   commit message or pull request body.
4. Build: write the acceptance tests first and commit them red, then implement until `make verify` passes.
5. When the work is done, move a large change's folder to `plans/done/` in the same change, so `make verify`
   checks that every test and `INV-xx` the table names exists.

Never run this skill on your own; it stands for the owner's approval.
