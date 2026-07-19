## include.local.mk — bin/ repo-specific overrides
## Committed alongside Makefile. Edit this file, never Makefile.
## Governed by r-cio-install91-plugin-sync Principle V

PLUGIN_REPO ?= $(WS_DIR)/git/src/sys/tne-plugins

## test: run all bats unit tests (CI-safe, no live services)
.PHONY: test
test:
	bats tests/ --filter-tags unit

## test-all: run every bats test including system-tagged (needs live services)
.PHONY: test-all
test-all:
	bats tests/

## ai-test-scripts: bats unit tests for check-ai.sh and start-ai.sh
.PHONY: ai-test-scripts
ai-test-scripts:
	bats tests/ai-stack.bats --filter-tags unit

## ai-test-scripts-system: bats system tests (requires live AI stack)
.PHONY: ai-test-scripts-system
ai-test-scripts-system:
	bats tests/ai-stack.bats --filter-tags system

## ai-test-scripts-all: all bats tests for AI stack scripts
.PHONY: ai-test-scripts-all
ai-test-scripts-all:
	bats tests/ai-stack.bats

## tne-start-ai-test: unit tests for tne-start-ai.sh
.PHONY: tne-start-ai-test
tne-start-ai-test:
	bats tests/tne-start-ai.bats --filter-tags unit
