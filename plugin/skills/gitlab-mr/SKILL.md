---
name: gitlab-mr
description: Open a GitLab merge request for the current branch with git push options, with no extra tools. Use when the repository's remote is on GitLab and the user asks for a merge request (MR).
---

# GitLab merge request

GitLab creates a merge request from options sent with `git push`. No CLI or token beyond the one `git push`
already uses is needed. On GitHub, use Claude Code's standard commands instead.

1. Read the repository's `AGENTS.md` for the branch model: the target branch, and whether `main` is protected.
   Never push to the target branch itself.
2. Run `make verify` and make sure it passes. The pre-push hook, when the repository has one, runs it again.
3. Push the branch with the merge request options:

   ```sh
   git push -u origin HEAD \
     -o merge_request.create \
     -o merge_request.target=<target-branch> \
     -o merge_request.title="<title>" \
     -o merge_request.description="<summary>"
   ```

   - Keep the title under 72 characters, in the repository's commit-message language.
   - The description says what changed, why, and how it was checked. A push option cannot hold a line break, so
     keep it to one paragraph; add more in GitLab afterward if needed.
   - Add `-o merge_request.remove_source_branch` when the repository deletes merged branches.
   - Without more options the merge request opens ready for review.
   - Add `-o merge_request.draft` only when something remains: a question for the owner, or planned work. Start
     the description with what remains. A later push cannot remove the draft mark, so once that is settled, tell
     the user to mark the merge request ready in GitLab.
4. GitLab prints the merge request's URL in the push output (lines starting `remote:`). Give that URL to the user.
   If no URL appears, the server ignored the options: tell the user, with the push output.

To push more commits to the same merge request, push the branch again without `-o` options.
