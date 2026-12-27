---
name: release
description: Tag the tip of the remote default branch with the next CalVer tag (vYY.MM.X) and publish a GitHub or GitLab release.
disable-model-invocation: true
---

# Tag and release the default branch

The host is GitHub when the `origin` URL is on github.com, GitLab otherwise; use `gh` or `glab`. If release_tag
(see Branches) is not `calver`, ask the user for the tag instead of computing one. Write the notes in the
repository's language, Japanese by default.

## The next tag

1. `git fetch --tags origin` and `git fetch origin <default>`.
2. `env TZ=Asia/Tokyo date '+%y.%m'` prints this month as `YY.MM`. List its tags with `git tag -l 'vYY.MM.*'`.
3. The new tag is `vYY.MM.X`, where `X` is the largest existing `X` plus one, or `1` when the month has none
   (example: `v26.09.2`).

## Steps

1. If `git tag --points-at origin/<default>` already lists a `vYY.MM.X` tag, create no new tag. If a release exists
   for it (`gh release view <tag>` or `glab release view <tag>`), report it and stop; otherwise create only the
   release for that tag (step 4).
2. The previous tag: the first line of `git tag -l --sort=-v:refname 'v[0-9][0-9].[0-9][0-9].*'`.
3. The notes, from `git log --oneline <previous>..origin/<default>`: one line per change a user notices, in words a
   user understands. Keep a leading `#<issue>`. Leave out merge commits and formatting-only changes.
4. Create the tag and the release:
   - GitHub: `gh release create <tag> --target <default> --title "<tag>" --notes "<notes>"`
   - GitLab: `glab release create <tag> --ref <default> --name "<tag>" --notes "<notes>"`
5. Report the release URL and the notes.

## Branches

Run `git fetch origin`, then read the branches from the repository's `AGENTS.md`: a `## Branch model` heading
followed by a fenced yaml block with `default`, `integration`, `qa`, and `release_tag` (`qa: none` means no QA
branch). For a key the block does not set, or with no block:

- default: `git symbolic-ref --short refs/remotes/origin/HEAD`, without the `origin/` prefix.
- integration: `develop` when `origin/develop` exists, otherwise the default branch.
- qa: `qa` when `origin/qa` exists, otherwise none.
- release_tag: `calver`.
