SHELL := /bin/bash

-include .env

ACCT_A  ?= nishan-paul-2022
ACCT_B  ?= nishan-paul-hello
TOKEN_B ?=

DATAFILE ?= data/repos.tsv
GH       ?= gh
RUN       = $(if $(DRYRUN),echo DRY>,)

.PHONY: help pull push

help:
	@echo "  make pull           Pull desc+topics from $(ACCT_A) -> $(DATAFILE)"
	@echo "  make push           Apply $(DATAFILE) to BOTH accounts"

pull:
	@mkdir -p $(dir $(DATAFILE))
	@echo ">> pulling $(ACCT_A) -> $(DATAFILE)"
	@$(GH) api "users/$(ACCT_A)/repos?per_page=100&type=owner&sort=full_name" --paginate \
	  --jq '.[] | [.name, (.description // ""), ((.topics // []) | join(","))] | @tsv' \
	  > $(DATAFILE)
	@echo ">> wrote $$(wc -l < $(DATAFILE)) repos"

push:
	@test -f $(DATAFILE) || { echo "No $(DATAFILE) — run 'make pull' first."; exit 1; }
	@apply() { \
	  acct="$$1"; env="$$2"; \
	  echo ">> pushing to $$acct $(if $(DRYRUN),(dry run),)"; \
	  while IFS=$$'\t' read -r repo desc topics; do \
	    [ -z "$$repo" ] && continue; \
	    case "$$repo" in \#*) continue;; esac; \
	    echo "  - $$acct/$$repo"; \
	    $(RUN) $$env $(GH) repo edit "$$acct/$$repo" --description "$$desc"; \
	    if [ -z "$$topics" ]; then \
	      $(RUN) bash -c "echo '{\"names\":[]}' | $$env $(GH) api --method PUT 'repos/$$acct/$$repo/topics' --input -"; \
	    else \
	      args=(); for t in $$(echo "$$topics" | tr ',' ' '); do args+=(-f "names[]=$$t"); done; \
	      $(RUN) $$env $(GH) api --method PUT "repos/$$acct/$$repo/topics" "$${args[@]}"; \
	    fi; \
	  done < $(DATAFILE); \
	}; \
	apply "$(ACCT_A)" ""; \
	apply "$(ACCT_B)" "GH_TOKEN=$(TOKEN_B)"
