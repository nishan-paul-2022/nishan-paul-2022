# ─────────────────────────────────────────────────────────────────────────────
#  GitHub repo descriptions + topics (tags) manager
#
#  Model:  pull ONCE from account A  →  edit data/repos.tsv  →  push to BOTH accounts
#          (both accounts mirror the same descriptions + topics)
#
#  Workflow:   make pull   →  edit data/repos.tsv  →  make push
#
#  Needs: GitHub CLI (`gh`). Nothing here runs until YOU invoke a target.
#  Preview any change without touching GitHub:  make push DRYRUN=1
# ─────────────────────────────────────────────────────────────────────────────

SHELL := /bin/bash

# ==== CONFIG — set your two usernames ========================================
ACCT_A ?= nishan-paul
ACCT_B ?= second-account

# Pull always reads from account A (the source of truth).
# Max repos to pull.
LIMIT  ?= 200

# The single editable data file both accounts are pushed from.
DATA     ?= data
DATAFILE ?= $(DATA)/repos.tsv

# Auth: EITHER leave tokens empty (push will `gh auth switch` per account
#       automatically), OR set a token per account here / on the CLI.
TOKEN_A ?=
TOKEN_B ?=

# ==== internals ==============================================================
GH      ?= gh
GHENV    = $(if $(TOKEN),GH_TOKEN=$(TOKEN) ,)
GHX      = $(GHENV)$(GH)
RUN      = $(if $(DRYRUN),echo DRY>,)

.PHONY: help pull show push push-a push-b \
        auth-a auth-b whoami-a whoami-b _push _whoami _auth

# ==== top-level targets ======================================================
help:
	@echo "GitHub description + topics manager"
	@echo ""
	@echo "  make pull           Pull current desc+topics from $(ACCT_A) -> $(DATAFILE)"
	@echo "  make show           Pretty-print the data file"
	@echo ""
	@echo "  make push           Apply $(DATAFILE) to BOTH accounts ($(ACCT_A) + $(ACCT_B))"
	@echo "  make push-a         Apply to account A only ($(ACCT_A))"
	@echo "  make push-b         Apply to account B only ($(ACCT_B))"
	@echo "  make push DRYRUN=1  Print the gh commands instead of running them"
	@echo ""
	@echo "  make auth-a         Switch active gh login to $(ACCT_A)"
	@echo "  make auth-b         Switch active gh login to $(ACCT_B)"
	@echo "  make whoami-a/-b    Show who gh thinks you are for that account"
	@echo ""
	@echo "Set the two usernames at the top of the Makefile first."

# ---- pull (account A only) --------------------------------------------------
# One tab-separated row per repo:  name <TAB> description <TAB> topic1,topic2,...
pull:
	@mkdir -p $(DATA)
	@echo ">> pulling $(ACCT_A) -> $(DATAFILE)"
	@$(if $(TOKEN_A),GH_TOKEN=$(TOKEN_A) ,)$(GH) api \
	  "users/$(ACCT_A)/repos?per_page=100&type=owner&sort=full_name" --paginate \
	  --jq '.[] | [.name, (.description // ""), ((.topics // []) | join(","))] | @tsv' \
	  > $(DATAFILE)
	@echo ">> wrote $$(wc -l < $(DATAFILE)) repos"

# ---- show -------------------------------------------------------------------
show:
	@test -f $(DATAFILE) || { echo "No $(DATAFILE) — run 'make pull' first."; exit 1; }
	@awk -F '\t' '{printf "• %-28s %s\n    topics: %s\n", $$1, $$2, $$3}' $(DATAFILE)

# ---- push (both accounts from the one file) ---------------------------------
push: push-a push-b
push-a:
	@$(MAKE) --no-print-directory _push ACCT=$(ACCT_A) TOKEN=$(TOKEN_A)
push-b:
	@$(MAKE) --no-print-directory _push ACCT=$(ACCT_B) TOKEN=$(TOKEN_B)

# Applies description + topics from $(DATAFILE) to every repo under $(ACCT).
# Blank lines and lines beginning with # are skipped.
_push:
	@test -f $(DATAFILE) || { echo "No $(DATAFILE) — run 'make pull' first."; exit 1; }
	@echo ">> pushing to $(ACCT) $(if $(DRYRUN),(dry run),)"
	@if [ -z "$(DRYRUN)" ] && [ -z "$(TOKEN)" ]; then $(GH) auth switch --user $(ACCT) >/dev/null 2>&1 || true; fi
	@while IFS=$$'\t' read -r repo desc topics; do \
	  [ -z "$$repo" ] && continue; \
	  case "$$repo" in \#*) continue;; esac; \
	  echo "  - $(ACCT)/$$repo"; \
	  $(RUN) $(GHX) repo edit "$(ACCT)/$$repo" --description "$$desc"; \
	  if [ -z "$$topics" ]; then \
	    $(RUN) bash -c 'echo "{\"names\":[]}" | $(GHX) api --method PUT "repos/$(ACCT)/'"$$repo"'/topics" --input -'; \
	  else \
	    args=(); for t in $$(echo "$$topics" | tr ',' ' '); do args+=(-f "names[]=$$t"); done; \
	    $(RUN) $(GHX) api --method PUT "repos/$(ACCT)/$$repo/topics" "$${args[@]}"; \
	  fi; \
	done < $(DATAFILE)

# ---- auth helpers -----------------------------------------------------------
auth-a:
	$(GH) auth switch --user $(ACCT_A)
auth-b:
	$(GH) auth switch --user $(ACCT_B)

whoami-a:
	@$(MAKE) --no-print-directory _whoami ACCT=$(ACCT_A) TOKEN=$(TOKEN_A)
whoami-b:
	@$(MAKE) --no-print-directory _whoami ACCT=$(ACCT_B) TOKEN=$(TOKEN_B)
_whoami:
	@$(GHX) api user --jq '.login' || true
