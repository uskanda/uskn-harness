---
name: switch-base
description: Switch to the integration branch and update it to the latest remote state. Use when the user wants to go back to the base branch before starting new work.
argument-hint: "[branch]"
---

# Switch to the base branch and update it

The target is `$ARGUMENTS` when given, otherwise the integration branch (see Branches).

1. Run `git status --porcelain`. If it lists anything, show the list, ask the user to commit or stash first, and
   stop.
2. `git switch <target>`.
3. `git pull --ff-only`. If it cannot fast-forward, stop and report. Do not merge or rebase on the base branch.
4. Report `git log --oneline -5`.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
