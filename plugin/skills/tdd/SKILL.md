---
name: tdd
description: Test-driven development as the harness checks it - write the acceptance test first, commit it red alone, then make it pass. Use when implementing a feature or fixing a bug in a repository with a verify convention.
---

# TDD

`make verify` checks that each change's tests catch the change: the tests fail on the tree before the change and
pass after it. Work in that order.

1. **Name the behavior.** Write the test's name as the behavior a user sees, in the repository's test-name language.
   One test per behavior. For a bug, the name states the correct behavior.
2. **Write the test and watch it fail.** Run only that test. It must fail for the reason you expect, not because of
   a typo or a missing import. Commit the test alone: this is the red commit.
3. **Make it pass.** Write the least code that passes the test. Run the test, then `make verify`.
4. **Clean up.** Refactor with the tests passing. Keep refactors in their own commit.

## Rules

- Do not edit a test after its red commit to make it pass. If the test was wrong, stop and ask the owner; a change
  to it needs a `Test-Amend: <reason>` trailer, and the owner's approval comes first.
- A change that adds no test says why in a `Test-Exempt: <kind>: <reason>` trailer. The kinds are `refactor`,
  `config`, `generated`, `ui-visual`, `removal`, and `spike`.
- Test behavior through the public surface: the command, the API, the screen. Do not test private helpers.
- Never skip, disable, or loosen a test to get green.
- When a test is hard to write, the design is usually the problem. Say so before working around it.
- Keep test files under the repository's test folder and temporary files under `$TMPDIR`.
