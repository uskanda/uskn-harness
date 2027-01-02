# uskn-harness

A thin harness for agentic coding across the owner's products. Each part is a hypothesis about what the model
cannot do alone; a part whose effect can no longer be measured is retired.

This file holds the rules for working in this repository. What the harness does, and what it asks of product
repositories, is in `README.md`.

## Hard constraints

Invariants. Each has a test that carries its number; `make verify` runs them. Adding, changing, or removing one
needs the owner's approval and a commit trailer `Invariant-Change: INV-xx`.

- INV-01: `AGENTS.md` is the only instruction file. The repository tracks no `CLAUDE.md`.
- INV-02: Every invariant here has a test that carries its number, every test carrying a number names an invariant here, and there are at most 30.
- INV-03: `make verify` is the verify convention: it runs every check, and CI runs the same target.
- INV-04: Everything fetched from outside, CI actions included, is pinned in one file: a 40-character commit SHA, or a version with a checksum, each with the date it was last checked.
- INV-05: Scripts and tests run on Linux and on macOS, on what each system ships plus the pinned tools.
- INV-06: The harness requires three things of a product repository: `AGENTS.md`, `README.md`, and a `verify` target. Everything else is opt-in.
- INV-07: The pre-push hook, here and in the template for product repositories, runs the verify convention; the settings beside it deny an agent's `git push --no-verify`.
- INV-08: Writes stay inside the project root, the temp directory, and the directories a person added for this session (`/add-dir`). No settings the harness ships grant more, except a host's settings under `hosts/`, which the owner writes for that machine. Otherwise work reaches another repository as a pull request or a handoff document.
- INV-09: Only a person loosens a limit. No settings the harness ships let the agent edit settings, permissions, or sandbox configuration, or run `uskn-harness install` or `uskn-harness init`.
- INV-10: The user layer carries conveniences only: the plugin ships skills, and no hooks or mods. Whatever a repository needs to pass `make verify` or to stop a bad push lives in that repository.
- INV-11: `uskn-harness install` and `uskn-harness init` show each change before writing and leave files they do not manage as they are; `install --adopt` backs such a file up before taking it over.
- INV-12: Self-improvement never applies itself. A proposed change arrives as a draft pull request with its eval results, a report without a change as an issue. Two changes are automatic: moving `stable` to a commit that passed the evals, and moving the pins of external skills and plugins to commits that have been out for seven days and pass every check of `scripts/update-plugins.sh`, in a pull request that changes the pins alone and is merged once its own checks pass.
- INV-13: The outcomes log holds a timestamp, a check name, a kind from a closed list, and a count: no prose, paths, or commands.

## Tests

Write the test first and commit it red, alone, before the change that makes it pass. `make verify` checks the
result, not the order: each changed behavior has a test that fails on the base tree and passes on the changed tree.
A change with no such test states why in a `Test-Exempt: <kind>: <reason>` trailer. Editing a test after its red
commit needs the owner's approval and a `Test-Amend: <reason>` trailer; ask before adding one.
Tests keep their temporary files under `$TMPDIR`, so `make verify` passes inside the `dev` sandbox.
CI runs a pull request on Linux alone; macOS runs after the merge to `main`. When you work on a Mac, run
`make verify` there before you open the pull request, and write its result in the description.

## Planning

`/spec <idea>` ends in one decision table: every decision that is the owner's to make, each with a recommendation
and a tier. The owner answers `/ok`, with overrides. Default tier is history; promote a row to behavior or
invariant only when later work must keep it, and name its test or `INV-xx` in the row. Recommend the interview
(`/spec --grill`) when the table holds five or more owner decisions or any irreversible effect.

## Records

Three tiers. An invariant binds. A behavior binds through its test and the README. Everything else is history:
ADRs, commit messages, and planning folders explain why and bind nothing. Where history disagrees with the code
and tests, follow the code and tests and say so.

## Language

`AGENTS.md`, skills, and code comments are English, except `japanese-audit`, which is Japanese like its examples.
README, ADRs, commit messages, and test names are Japanese.
