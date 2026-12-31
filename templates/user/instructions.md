# Common instructions

Placed in the user layer by `uskn-harness install`. These are conveniences: each repository's `AGENTS.md`, settings,
and checks hold the rules it needs, and they win where they differ from this file.

- Before changing a repository, read its `AGENTS.md` and `README.md`.
- Before saying work is done, run the repository's verify convention (`make verify`) and report its result as it is.
- In a change to code, once `make verify` passes and before the last commit, run `/code-review medium` once,
  with new files added (`git add`); fix what it finds, run `make verify` again, and commit the fixes with the rest.
  If all is committed already, run it before opening the pull or merge request. Skip it for documents only.
- Before you hand over a command, a screen or an integration, run it where it will be used;
  if that is unsafe or impossible, say it is untested.
- To plan a change, use `/spec`. The owner approves with `/ok`.
- For Japanese documents, use the `japanese-writing` skill; for English, `english-writing`.
- For a merge request on GitLab, use the `gitlab-mr` skill. On GitHub, use the standard commands.
- When `make verify` passes and nothing remains to settle, open a pull or merge request ready for review, not a draft.
  When a question for the owner or planned work remains, open it as a draft, start its description with what
  remains, and mark it ready once that is settled.
- Keep temporary files under `$TMPDIR`. Leave a temporary folder before you remove it.
- Run `cd` alone, and `git`, `gh`, `glab` one plain call each: a pipe, `&&`, `$(...)`, `>` or `git -C`
  loses sign-in.
- Leave the sandbox only after it stops a command. For root wrappers, `uskn-harness sudo <name>`.
- Write memory files with Edit or Write, not from the shell.
- Do not ask before you read, work on a feature branch, or open a pull or merge request.
- Ask once, at the start, for all that only the owner can do (a secret, a device, an account), and work on
  meanwhile.
