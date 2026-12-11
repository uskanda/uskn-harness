# The verify convention: `make verify` runs every check. CI runs the same target.
# Tools pinned in versions.txt are installed by `make setup` into .tools/bin.

SHELL := /bin/sh
export PATH := $(CURDIR)/.tools/bin:$(PATH)

CHECKS := check-invariants check-versions check-adr check-assumptions check-shell check-tests

.PHONY: verify setup $(CHECKS)

verify: $(CHECKS)

setup:
	sh scripts/setup.sh versions.txt .tools

check-invariants:
	sh scripts/check-invariants.sh AGENTS.md tests

check-versions:
	sh scripts/check-versions.sh versions.txt .github/workflows

check-adr:
	sh scripts/check-adr.sh docs/adr

check-assumptions:
	sh scripts/check-assumptions.sh docs/assumptions.md

check-shell:
	@command -v shellcheck >/dev/null 2>&1 || { echo "check-shell: shellcheck is missing; run make setup"; exit 1; }
	shellcheck --shell=sh -x scripts/*.sh tests/*.sh

check-tests:
	sh scripts/run-tests.sh tests
