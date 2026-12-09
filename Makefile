SHELL := /bin/bash

-include .env

ACCT_A  ?= nishan-paul-2022
ACCT_B  ?= nishan-paul-hello
TOKEN_B ?=

REPOS_DIR ?= ..
DATAFILE  ?= assets/repos.csv
GH        ?= gh
RUN        = $(if $(DRYRUN),echo DRY>,)

REPOS = $(shell find "$(REPOS_DIR)" -maxdepth 1 -mindepth 1 -type d -exec test -e '{}/.git' \; -print | xargs -n1 basename | sort)

.PHONY: help pull push

help:
	@echo "  make pull           Pull desc+topics for Documents/ repos from $(ACCT_A) -> $(DATAFILE)"
	@echo "  make push           Apply $(DATAFILE) to BOTH accounts"
	@echo ""
	@echo "CSV columns: repo,description,topics   (topics = space-separated)"

pull:
	@mkdir -p $(dir $(DATAFILE))
	@echo ">> pulling $(words $(REPOS)) repos under $(REPOS_DIR)/ from $(ACCT_A) -> $(DATAFILE)"
	@printf 'repo,description,topics\n' > $(DATAFILE)
	@for name in $(REPOS); do \
	  row=$$($(GH) api "repos/$(ACCT_A)/$$name" --jq '[(.description // ""), ((.topics // []) | join(" "))] | @tsv' 2>/dev/null) \
	    || { echo "  !! skip $$name (not found on $(ACCT_A))"; continue; }; \
	  desc=$$(printf '%s' "$$row" | cut -f1); \
	  topics=$$(printf '%s' "$$row" | cut -f2); \
	  python3 -c 'import csv,sys; csv.writer(sys.stdout).writerow(sys.argv[1:4])' "$$name" "$$desc" "$$topics" >> $(DATAFILE); \
	done
	@echo ">> wrote $$(($$(wc -l < $(DATAFILE))-1)) repos"

push:
	@test -f $(DATAFILE) || { echo "No $(DATAFILE) — run 'make pull' first."; exit 1; }
	@apply() { \
	  acct="$$1"; env="$$2"; \
	  echo ">> pushing to $$acct $(if $(DRYRUN),(dry run),)"; \
	  python3 -c 'import csv,sys;[print("\t".join([r["repo"],r.get("description") or "",r.get("topics") or ""])) for r in csv.DictReader(open(sys.argv[1]))]' "$(DATAFILE)" | \
	  while IFS=$$'\t' read -r repo desc topics; do \
	    [ -z "$$repo" ] && continue; \
	    echo "  - $$acct/$$repo"; \
	    $(RUN) $$env $(GH) repo edit "$$acct/$$repo" --description "$$desc"; \
	    if [ -z "$$topics" ]; then \
	      $(RUN) bash -c "echo '{\"names\":[]}' | $$env $(GH) api --method PUT 'repos/$$acct/$$repo/topics' --input -"; \
	    else \
	      args=(); for t in $$topics; do args+=(-f "names[]=$$t"); done; \
	      $(RUN) $$env $(GH) api --method PUT "repos/$$acct/$$repo/topics" "$${args[@]}"; \
	    fi; \
	  done; \
	}; \
	apply "$(ACCT_A)" ""; \
	apply "$(ACCT_B)" "GH_TOKEN=$(TOKEN_B)"
