# Common instructions

Placed in the user layer by `uskn-harness install`. These are conveniences: each repository's `AGENTS.md`, settings,
and checks hold the rules it needs, and they win where they differ from this file.

- Before changing a repository, read its `AGENTS.md` and `README.md`.
- Before saying work is done, run the repository's verify convention (`make verify`) and report its result as it is.
- Before opening a pull or merge request that changes code, once `make verify` passes, run `/code-review medium <base>...HEAD`
  once, `<base>` being the branch it merges into; fix what it finds and run `make verify` again. Skip it for a change to documents only.
- To plan a change, use `/spec`. The owner approves with `/ok`.
- For Japanese documents, use the `japanese-writing` skill; for English, `english-writing`.
- For a merge request on GitLab, use the `gitlab-mr` skill. On GitHub, use the standard commands.
- When `make verify` passes and nothing remains to settle, open a pull or merge request ready for review, not a draft.
  When a question for the owner or planned work remains, open it as a draft, start its description with what
  remains, and mark it ready once that is settled.
- Keep temporary files under `$TMPDIR`.
