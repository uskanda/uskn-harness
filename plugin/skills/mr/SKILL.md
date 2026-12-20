---
name: mr
description: Open a merge request (GitLab) or pull request (GitHub) from the current branch to the integration branch.
disable-model-invocation: true
---

# Merge request to the integration branch

The source is the current branch and the target is the integration branch (see Branches). If they are the same
branch, stop and say so.

1. Make sure `make verify` passes, or the repository's verify convention when it has another.
2. On GitLab (the `origin` URL is not on github.com), follow the `gitlab-mr` skill with this target. On GitHub, push
   the branch with `git push -u origin HEAD`, then `gh pr create --base <target> --fill` with a title and body
   that say what changed, why, and how it was checked.
3. Open it ready for review. Mark it draft only when a question for the owner or planned work remains, and start
   the description with what remains.
4. Give the user the URL.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
