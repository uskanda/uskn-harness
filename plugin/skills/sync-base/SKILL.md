---
name: sync-base
description: Merge the latest remote integration branch into the current branch, fast-forwarding when it can. Use when the user wants the current branch updated with the base branch.
argument-hint: "[base-branch]"
---

# Merge the remote base branch into the current branch

The base is `$ARGUMENTS` when given, otherwise the integration branch (see Branches).

1. Run `git status --porcelain`. If it lists anything, show the list, ask the user to commit or stash first, and
   stop without running anything else.
2. `git fetch origin <base>`.
3. `git merge --ff-only origin/<base>`. On success, go to step 5.
4. Otherwise `git merge --no-ff origin/<base>`, without asking and without offering a rebase. On conflicts, leave
   the merge in progress, list the files from `git diff --name-only --diff-filter=U`, and hand over to the user.
5. Report `git log --oneline -5` and whether it was a fast-forward or a merge commit.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
