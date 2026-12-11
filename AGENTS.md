# uskn-harness

A thin harness for agentic coding across the owner's products. Each part is a hypothesis about what the model
cannot do alone; a part whose effect can no longer be measured is retired.

## Hard constraints

Invariants. Each has a test tagged with its number; `make verify` runs them. Changing or removing one needs the
owner's approval and a commit trailer `Invariant-Change: INV-xx`.

- INV-01: `AGENTS.md` is the only instruction file. The repository tracks no `CLAUDE.md`.
- INV-02: Every invariant here has a test tagged `inv:INV-xx`, every such tag names an invariant here, and there are at most 30.
- INV-03: `make verify` is the verify convention: it runs every check, and CI runs the same target.
- INV-04: Everything fetched from outside is pinned: a 40-character commit SHA, or a version with a checksum.
- INV-05: Scripts and tests run on Linux and on macOS with the system `bash` and tools.
- INV-06: A product repository is required to carry three things only: `AGENTS.md`, `README.md`, and a `verify` target.
- INV-07: The pre-push hook runs the verify convention, and the repository settings deny an agent's `git push --no-verify`.
- INV-08: Writes stay inside the project root and the directories a person added for this session (`/add-dir`). Otherwise work reaches another repository as a pull request or a handoff document.
- INV-09: Only a person loosens a limit. No tier lets the agent edit settings, permissions, or sandbox configuration.
- INV-10: The user layer carries conveniences only. Whatever a repository needs to pass `make verify` or to stop a bad push lives in that repository.
- INV-11: The installer writes user-layer files only when a person runs it, shows each change before writing, and leaves files it does not manage as they are.
- INV-12: Self-improvement arrives as a draft pull request with its evidence. The one automatic change is moving `stable` to a commit that passed the evals.
- INV-13: The outcomes log holds counts and kinds only: no prose, paths, or commands.

## Tests

Write the test first and commit it red, alone, before the change that makes it pass. `make verify` checks the
result, not the order: each changed behavior has a test that fails on the base tree and passes on the changed tree.
A change with no such test states why in a `Test-Exempt: <kind>: <reason>` trailer. Editing a test after its red
commit needs the owner's approval and a `Test-Amend: <reason>` trailer; ask before adding one.
Tests keep their temporary files under `$TMPDIR`, so `make verify` passes inside the `dev` sandbox.

## Planning

`/spec <idea>` ends in one decision table: every decision that is the owner's to make, each with a recommendation
and a tier. The owner answers `/ok`, with overrides. Default tier is history; promote a row to behavior or
invariant only when later work must keep it, and name its test or `INV-xx` in the row. Recommend the interview
(`/spec --grill`) when the table holds five or more owner decisions or any irreversible effect.
A repository whose `AGENTS.md` declares its own planning convention (OpenSpec, for one) keeps it: `/spec` writes
that repository's artifacts in that repository's layout.

## Records

Three tiers. An invariant binds. A behavior binds through its test and the README. Everything else is history:
ADRs, commit messages, and planning folders explain why and bind nothing. Where history disagrees with the code
and tests, follow the code and tests and say so.

## Language

`AGENTS.md`, skills, and code comments are English. README, ADRs, commit messages, and test names are Japanese.
