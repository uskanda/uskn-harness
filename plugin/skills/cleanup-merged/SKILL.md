---
name: cleanup-merged
description: List local branches already merged into the remote integration branch and delete them after confirmation.
argument-hint: "[base-branch]"
disable-model-invocation: true
---

# Delete local branches merged into the base branch

The base is `$ARGUMENTS` when given, otherwise the integration branch (see Branches).

1. `git fetch --prune origin`.
2. The candidates are the local branches merged into `origin/<base>`, without the current branch and the long-lived
   ones (default, integration, qa, `main`, `master`, `develop`):

   ```sh
   git branch --format='%(refname:short)' --merged "origin/<base>" \
     | grep -vxE "$(git branch --show-current)|<default>|<integration>|<qa>|main|master|develop"
   ```

   Run it as it is, an exception to the one-plain-command rule for git: the filter keeps the long-lived branches
   off the list, and it reads local branches only, so it needs no sign-in.
3. If nothing is listed, say so and stop.
4. Show the list and ask whether to delete all of them; the user may name a subset.
5. On approval, `git branch -d <branch>` for each. If git refuses one as not fully merged, leave it and report it.
   Never use `-D`.
6. Report the branches deleted and any left behind.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
