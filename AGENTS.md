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

## Records

Three tiers. An invariant binds. A behavior binds through its test and the README. Everything else is history:
ADRs, commit messages, and planning folders explain why and bind nothing. Where history disagrees with the code
and tests, follow the code and tests and say so.

## Language

`AGENTS.md`, skills, and code comments are English. README, ADRs, commit messages, and test names are Japanese.
