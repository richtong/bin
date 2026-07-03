# Makefile for richtong/bin
#
# Release tag
TAG=0.9

# adjust this for where ./src/lib is and add your own
# Note that current directory is always included so you can
# can insert your own include in the CWD if you want to override
# https://runebook.dev/en/docs/gnu_make/include
# this directive does not seem to work
# note that .INCLUDE_DIRS is a read-only list so we need our own variable
# if you are in a ws controlled repo otherwise you  need a path
# INCLUDE_DIRS ?= ../lib
# INCLUDE_DIRS ?= $(HOME)/ws/git/src/lib
WS_DIR ?= $(HOME)/ws
INCLUDE_DIRS ?= $(WS_DIR)/git/src/lib
# adjust for your org
ORG ?= tne


# list these in reverse order so the most general is last

# Adjust these assuming this is a ./src submodule
# https://www.gnu.org/software/make/manual/html_node/Foreach-Function.html
# Note that - means to ignore errors, but this is actually checks
# LIB_PATH ?= ../lib
# ifneq ($(wildcard include.mk),)
# include "$(LIB_PATH)/include.mk"
# endif
-include $(INCLUDE_DIRS)/include.mk
-include $(INCLUDE_DIRS)/include.ai.mk
-include $(INCLUDE_DIRS)/include.sys.mk
# -include $(INCLUDE_DIRS)/include.airflow.mk
# -include $(INCLUDE_DIRS)/include.docker.mk
# -include $(INCLUDE_DIRS)/include.gcp.base.mk
# -include $(INCLUDE_DIRS)/include.gcp.mk
# -include $(INCLUDE_DIRS)/include.hugo.mk
# -include $(INCLUDE_DIRS)/include.jupyter.mk
# -include $(INCLUDE_DIRS)/include.node.mk
# -include $(INCLUDE_DIRS)/include.python.mk
# -include $(INCLUDE_DIRS)/include.rhash.mk

# normally your organization stuff appears last
-include $(INCLUDE_DIRS)/include.$(ORG).mk

## test: run all bats unit tests (CI-safe — no live services, per r-cto-dev91)
.PHONY: test
test:
	bats tests/ --filter-tags unit

## test-all: run every bats test including system-tagged (needs live services)
.PHONY: test-all
test-all:
	bats tests/

## ai-test-scripts: bats unit tests for check-ai.sh and start-ai.sh (no live services needed)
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
