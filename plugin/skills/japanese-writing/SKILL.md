---
name: japanese-writing
description: Rules for writing Japanese in plain, checkable Japanese - documents (README, ADRs, commit messages, test names, plans) and any sentence or paragraph, with the textlint settings that check them. Use whenever writing Japanese text, or rewriting, proofreading, or making Japanese text easier to read (読みやすく直す、校正、添削、言い換え), including a sentence the user pastes.
---

# Japanese writing

Write Japanese that a reader understands on the first pass and that a tool can check.

## Style

- Write documents in the plain form (である調), body text and lists alike. Text in the product's voice, such as
  screen text and web pages, keeps the form the product uses. Never mix the two in one document.
- One sentence states one fact. Keep sentences under about 80 characters; split a sentence that needs more than
  three 読点.
- Put the conclusion first: what happens, then the condition, then the reason.
- Name the actor of every action. 「所有者が承認する」, not 「承認される」.
- Write a sentence that reads right the first time, from left to right. Reorder or split it when the reader would
  first take the wrong actor, and replace 「これ」「それ」 with the name when it could point to two things.
- Write numbers in half-width digits. Use full-width 「、」「。」 and full-width parentheses in prose;
  half-width parentheses are for code.
- A heading is a noun phrase without a period. It names its subject or what changed, not 「概要」 or 「ポイント」
  when a specific name exists.

## Words

- Use the term the field's readers already use, whether it is katakana, kanji, or an ordinary word: バックアップ, not 控え;
  バージョン, not 版; ウィンドウ, not 窓; ダウンロードする, not 取り寄せる. Do not coin a plain-word substitute. When a term
  may be unknown to the reader, keep it and explain it once.
- Replace a loanword only when the ordinary word is at least as common for the same thing: 設定 over コンフィグ.
- Use one word for one thing, and never one word for two things. When the repository has a glossary
  (`docs/glossary.yml`), use its `term` and never an `avoid` alias.
- Use the verb that says what happens: 表示する or 出力する, not 出す; 追加する, not 足す; 適用される, not 効く.
  Where the noun is itself an action, do not add another verb: 「検証する」, not 「検証を実施する」.
- Do not give software human acts: 「応答しない」, not 「返事をくれない」.
- Keep proper names and command names as they are, in backquotes.

## Content

- Do not write emphasis words that carry no fact: 非常に, 大幅に, しっかり, 適切に. Write the number or the condition.
  In place of 「重要である」, write what happens otherwise.
- Write 「〜ではなく」 only to rule out something the reader would otherwise assume or do.
- Leave out announcements of what comes next, a closing that repeats the text, and items added to make three.
- State what is known as it is known. Do not turn hearsay, a guess, or a proposal into a fact or a decision, and do
  not present two events as cause and effect without a source for it.
- Write for a reader who has not seen the conversation: no replies to the person who asked, no working names, and no
  drafting notes.

## Structure

- A table is for items that share the same columns. A list is for parallel items. Prose is for reasoning, and for
  one course of events; do not cut it into bullets with bold labels.
- Put a condition that changes what the reader does in the sentence, not in parentheses.
- Keep a document to one purpose. Move rules that bind work into the instruction file; keep history in ADRs and
  commit messages.
- Link to the file that holds a fact instead of repeating it.

## Revising

- Change a sentence only when you can say what the reader would miss or misread.
- Keep the text's facts: numbers, conditions, negations, and certainty. Keep its form (である or です・ます) unless asked.
  Compare the result with the original before you return it.
- Add no fact, reason, or name that the source lacks. When two readings lead to different actions, ask.
- To review a whole product's text or a set of documents, use the `japanese-audit` skill when it is available.

## Checking

The rules above that a tool can check are in two files beside this one, both
`textlint-rule-preset-ja-technical-writing`: `textlintrc.json` requires the plain form, and
`textlintrc-desumasu.json` requires です・ます, for text that keeps that form.

- In a repository whose `make verify` runs textlint, run `make verify`.
- Elsewhere, when `uskn-harness install` has put textlint in the user layer, run it with the tools folder first
  on `PATH`, because textlint starts the `node` installed beside it:
  `PATH="$HOME/.claude/uskn-harness/tools/bin:$PATH" textlint --config "${CLAUDE_SKILL_DIR}/textlintrc.json" <files>`

In text you write, fix every error textlint reports. When a rule is wrong for one sentence, rewrite the sentence
rather than disable the rule. In text you revise, fix the errors in the sentences you change and the mixed forms;
leave the others, and name them only when asked to review.
