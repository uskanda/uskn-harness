---
name: agent-docs
description: How to write documents that agents read - AGENTS.md, skills, and handoff notes - so they stay short, binding where they must, and testable. Use when creating or editing AGENTS.md, a SKILL.md, or instructions for another agent.
---

# Writing for agents

An agent reads every line of an instruction file on every task. Each line must earn that cost.

## AGENTS.md

- Keep it to the rules for working in the repository. What the product does belongs in `README.md`.
- Put the rules that must hold in a `## Hard constraints` section, numbered `INV-01`, `INV-02`, .... Each has a test
  that carries its number. A rule that no test can check is a preference: say so, or drop it.
- State each rule once, as an imperative or a fact. Give the reason in a clause only when the rule looks arbitrary
  without it.
- Do not copy what a tool already enforces or what the code shows. Point to the check instead.
- Name commands exactly as they are run: `make verify`, not "run the tests".
- Write the repository's branch model, and whether `main` has branch protection.
- Keep one instruction file. Do not add a `CLAUDE.md` beside `AGENTS.md`.

## Skills

- The front matter has `name` (the folder's name) and a `description` that says what the skill does and when to
  use it, in one or two sentences. The description decides when the skill loads.
- Keep `SKILL.md` under 500 lines. Move long references to files beside it and say when to read them.
- Where the order matters, write numbered steps, each one an action with a visible result. Elsewhere, write the
  outcome, the constraints, and how to check the result.
- Set `disable-model-invocation: true` for a skill that stands for a person's decision.

## Handoff notes

When work must continue in another session or repository, write what is done, what is left, the commands that
check it, and the open questions. Leave out the story of how you got there.

## Review before you commit

- Could a new agent follow this without asking? If not, add the missing fact.
- Is any line true only today? Move it to a commit message or a plan.
- Does any line contradict the code or tests? Fix one of them in the same change.
