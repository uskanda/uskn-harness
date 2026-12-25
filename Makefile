# The verify convention: `make verify` runs every check. CI runs the same target.
# Tools pinned in versions.txt are installed by `make setup` into .tools/bin.

SHELL := /bin/sh
export PATH := $(CURDIR)/.tools/bin:$(PATH)

CHECKS := check-invariants check-invariant-change check-versions check-adr check-assumptions check-parts check-shell check-tests check-plans check-change check-instructions check-glossary check-text

# Each check records a failure of the verify convention in the outcomes log before it fails.
FAIL = || { sh scripts/record-outcome.sh verify verify-fail 1; exit 1; }

.PHONY: verify setup behaviors update-plugins $(CHECKS)

verify: $(CHECKS)
	@sh scripts/record-outcome.sh verify verify-pass 1

setup:
	sh scripts/setup.sh versions.txt .tools

behaviors:
	@sh scripts/behaviors.sh AGENTS.md tests

# Move the external skills and plugins to the newest commits that have been out for seven days (README「固定の更新」).
update-plugins:
	sh scripts/update-plugins.sh versions.txt .claude-plugin/marketplace.json

check-invariants:
	sh scripts/check-invariants.sh AGENTS.md tests $(FAIL)

check-invariant-change:
	sh scripts/check-invariant-change.sh . $(FAIL)

check-versions:
	sh scripts/check-versions.sh versions.txt .github/workflows .claude-plugin/marketplace.json $(FAIL)

check-adr:
	sh scripts/check-adr.sh docs/adr $(FAIL)

check-assumptions:
	sh scripts/check-assumptions.sh docs/assumptions.md $(FAIL)

check-parts:
	sh scripts/check-parts.sh . $(FAIL)

check-shell:
	@command -v shellcheck >/dev/null 2>&1 || { echo "check-shell: shellcheck is missing; run make setup"; false; } $(FAIL)
	shellcheck --shell=sh -x scripts/*.sh tests/*.sh bin/uskn-harness .githooks/pre-push templates/*/.githooks/pre-push $(FAIL)

check-tests:
	sh scripts/run-tests.sh tests $(FAIL)

check-change:
	sh scripts/check-change.sh . $(FAIL)

check-plans:
	sh scripts/check-plans.sh . $(FAIL)

check-instructions:
	sh scripts/check-instructions.sh templates/user/instructions.md $(FAIL)

# The Japanese documents: README.md and docs/ (README「文章の検査」).
check-glossary:
	sh scripts/check-glossary.sh docs/glossary.yml README.md $$(find docs -type f -name '*.md' | sort) $(FAIL)

check-text:
	sh scripts/check-text.sh README.md docs $(FAIL)
