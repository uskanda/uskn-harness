---
name: rebase
description: Reorganize the commits since the branch left its base into 1-5 meaningful commits, without interactive git.
argument-hint: "[base-branch]"
disable-model-invocation: true
---

# Reorganize the commits on this branch

The commits since the branch left its base become 1-5 well-formed commits, and the tree stays the same. The base is
`$ARGUMENTS` when given, otherwise the integration branch (see Branches).

1. `git status --porcelain` must be empty; otherwise ask the user to commit or stash first, and stop. Note the
   branch and the commit that `git merge-base HEAD origin/<base>` prints, `<base-commit>` below, then list
   `git log --oneline <base-commit>..HEAD`.
2. Back up: `git branch backup/<branch>-<timestamp>`, with the timestamp that `date +%Y%m%d%H%M%S` prints.
3. Read the diff of each commit and group the changes by concern into 1-5 groups. Show the plan briefly.
4. `git reset --soft <base-commit>`, then `git reset -q`. Commit group by group with `git add <paths>` and
   `git commit -F -`, following the repository's commit-message rules. `git add -p` is interactive and not
   available: when one file belongs to two groups, keep it in one.
5. `git diff <backup-branch> --stat` must be empty. Show `git log --oneline <base-commit>..HEAD`.
6. If the branch was already pushed, the remote now needs a force push. Do not run it: give the user
   `git push --force-with-lease origin <branch>`.
7. Report the commit lists before and after and the backup branch. Delete the backup only when the user says so.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
