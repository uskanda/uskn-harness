---
name: mr-qa
description: Open a QA merge request (GitLab) or pull request (GitHub) from the current branch to the QA branch, keeping the source branch.
disable-model-invocation: true
---

# QA merge request

The source is the current branch and the target is the QA branch (see Branches). If the repository has no QA
branch, stop and say so.

1. Make sure `make verify` passes, or the repository's verify convention when it has another.
2. On GitLab (the `origin` URL is not on github.com), follow the `gitlab-mr` skill with this target and without
   `merge_request.remove_source_branch`: the branch goes on to the integration branch afterward. On GitHub, push
   with `git push -u origin HEAD`, then `gh pr create --base <qa> --fill`.
3. Say in the description that this is for QA and that the branch is kept.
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
