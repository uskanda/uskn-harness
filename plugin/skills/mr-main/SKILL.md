---
name: mr-main
description: Open a release merge request (GitLab) or pull request (GitHub) from the integration branch to the default branch.
disable-model-invocation: true
---

# Release merge request to the default branch

The source is the integration branch and the target is the default branch (see Branches). If they are the same
branch, the repository has no release step: stop and say so.

1. The source is the remote integration branch as it is; do not commit or push to it. List the commits it adds:
   `git log --oneline origin/<default>..origin/<integration>`. If there are none, stop and say so.
2. On GitLab (the `origin` URL is not on github.com), open the merge request without pushing new commits:
   `glab mr create --source-branch <integration> --target-branch <default>`. On GitHub:
   `gh pr create --head <integration> --base <default>`.
3. The title names the release; the body lists the changes from step 1 in words a user understands.
4. Open it ready for review. Mark it draft only when a question for the owner or planned work remains, and start
   the description with what remains.
5. Give the user the URL.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
