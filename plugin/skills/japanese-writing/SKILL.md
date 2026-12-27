---
name: japanese-writing
description: Rules for writing Japanese in plain, checkable Japanese - documents (README, ADRs, commit messages, test names, plans) and any sentence or paragraph, with the textlint settings that check them. Use whenever writing Japanese text, or rewriting, proofreading, or making Japanese text easier to read (読みやすく直す、校正、添削、言い換え), including a sentence the user pastes.
---

# Japanese writing

Write Japanese that a reader understands on the first pass and that a tool can check.

## Style

- Use the plain form (である調) in body text and lists. Do not mix in です・ます.
- One sentence states one fact. Keep sentences under about 80 characters; split a sentence that needs more than
  three 読点.
- Put the conclusion first: what happens, then the condition, then the reason.
- Name the actor of every action. 「所有者が承認する」, not 「承認される」.
- Use one word for one thing. When the repository has a glossary (`docs/glossary.yml`), use its `term` and never
  an `avoid` alias.
- Prefer ordinary Japanese words to katakana loanwords when an ordinary word exists: 設定 over コンフィグ,
  確認 over チェック in prose. Keep proper names and command names as they are, in backquotes.
- Do not write emphasis words that carry no fact: 非常に, 大幅に, しっかり, 適切に. Write the number or the condition.
- Write numbers in half-width digits. Use full-width 「、」「。」 and full-width parentheses in prose;
  half-width parentheses are for code.
- A heading is a noun phrase without a period.

## Structure

- A table is for items that share the same columns. A list is for parallel items. Prose is for reasoning.
- Keep a document to one purpose. Move rules that bind work into the instruction file; keep history in ADRs and
  commit messages.
- Link to the file that holds a fact instead of repeating it.

## Checking

The rules above that a tool can check are in `textlintrc.json` beside this file
(`textlint-rule-preset-ja-technical-writing`, with the plain form required).

- In a repository whose `make verify` runs textlint, run `make verify`.
- Elsewhere, when `uskn-harness install` has put textlint in the user layer, run it with the tools folder first
  on `PATH`, because textlint starts the `node` installed beside it:
  `PATH="$HOME/.claude/uskn-harness/tools/bin:$PATH" textlint --config "${CLAUDE_SKILL_DIR}/textlintrc.json" <files>`

Fix every error textlint reports. When a rule is wrong for one sentence, rewrite the sentence rather than disable
the rule.
