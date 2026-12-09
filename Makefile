SHELL := /bin/bash

-include .env

ACCT_A  ?= nishan-paul-2022
ACCT_B  ?= nishan-paul-hello
TOKEN_B ?=

REPOS_DIR ?= ..
DATAFILE  ?= assets/repos.csv
STATE     ?= .state
GH        ?= gh
RUN        = $(if $(DRYRUN),echo,)

REPOS = $(shell find "$(REPOS_DIR)" -maxdepth 1 -mindepth 1 -type d -exec test -e '{}/.git' \; -print | xargs -n1 basename | sort)

.PHONY: help pull push-a push-b

help:
	@echo "  make pull           Pull desc+topics for Documents/ repos from $(ACCT_A) -> $(DATAFILE)"
	@echo "  make push-a         Push CHANGED rows of $(DATAFILE) to account A ($(ACCT_A))"
	@echo "  make push-b         Push CHANGED rows of $(DATAFILE) to account B ($(ACCT_B))"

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

define APPLY
	@test -f $(DATAFILE) || { echo "No $(DATAFILE) — run 'make pull' first."; exit 1; }
	@acct="$(1)"; tok="$(2)"; snap="$(STATE)/$(1).csv"; mkdir -p "$(STATE)"; \
	  echo ">> pushing changed rows to $$acct $(if $(DRYRUN),(dry run),)"; \
	  tmp=$$(mktemp); \
	  python3 -c 'import csv,sys,os; k=lambda r:(r.get("description") or "",r.get("topics") or ""); cur={r["repo"]:k(r) for r in csv.DictReader(open(sys.argv[1]))}; snap=({r["repo"]:k(r) for r in csv.DictReader(open(sys.argv[2]))} if os.path.exists(sys.argv[2]) else {}); [print("\t".join([r,v[0],v[1]])) for r,v in cur.items() if snap.get(r)!=v]' "$(DATAFILE)" "$$snap" > "$$tmp"; \
	  if [ ! -s "$$tmp" ]; then echo "  (nothing changed)"; rm -f "$$tmp"; exit 0; fi; \
	  fail=0; \
	  while IFS=$$'\t' read -r repo desc topics; do \
	    [ -z "$$repo" ] && continue; \
	    echo "  - $$acct/$$repo"; \
	    $(RUN) env $$tok $(GH) repo edit "$$acct/$$repo" --description "$$desc" || fail=1; \
	    if [ -z "$$topics" ]; then \
	      echo '{"names":[]}' | $(RUN) env $$tok $(GH) api --method PUT "repos/$$acct/$$repo/topics" --input - || fail=1; \
	    else \
	      args=(); for t in $$topics; do args+=(-f "names[]=$$t"); done; \
	      $(RUN) env $$tok $(GH) api --method PUT "repos/$$acct/$$repo/topics" "$${args[@]}" || fail=1; \
	    fi; \
	  done < "$$tmp"; \
	  rm -f "$$tmp"; \
	  if [ "$$fail" = 0 ]; then $(if $(DRYRUN),:,cp "$(DATAFILE)" "$$snap"); echo ">> done"; else echo "!! some pushes failed; snapshot not updated — rerun to retry"; exit 1; fi
endef

push-a:
	$(call APPLY,$(ACCT_A),)

push-b:
	$(call APPLY,$(ACCT_B),GH_TOKEN=$(TOKEN_B))
