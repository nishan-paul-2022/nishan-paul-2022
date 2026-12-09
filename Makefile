SHELL := /bin/bash

-include .env

ACCT_A  ?= nishan-paul-2022
ACCT_B  ?= nishan-paul-hello
TOKEN_B ?=

REPOS_DIR ?= ..
DATAFILE  ?= assets/repos.csv
GH        ?= gh
GIT_NAME  ?= nishan.paul.hello@gmail.com
GIT_EMAIL ?= nishan.paul.hello@gmail.com
RUN        = $(if $(DRYRUN),echo,)

REPOS = $(shell find "$(REPOS_DIR)" -maxdepth 1 -mindepth 1 -type d -exec test -e '{}/.git' \; -print | xargs -n1 basename | sort)

.PHONY: help pull push rename create

help:
	@echo "  make pull                        Pull desc+topics for Documents/ repos from $(ACCT_A) -> $(DATAFILE)"
	@echo "  make push                        Push CHANGED rows of $(DATAFILE) to BOTH accounts"
	@echo "  make create NEW=name              Create an empty PRIVATE repo on both accounts + local folder + blank CSV row"
	@echo "  make rename OLD=old NEW=new      Rename a repo on both accounts + local folder + remotes + CSV"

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
	@acct="$(1)"; tok="$(2)"; \
	  echo ">> pushing rows changed since last commit to $$acct $(if $(DRYRUN),(dry run),)"; \
	  base=$$(mktemp); git show "HEAD:$(DATAFILE)" > "$$base" 2>/dev/null || true; \
	  tmp=$$(mktemp); \
	  python3 -c 'import csv,sys,os; k=lambda r:(r.get("description") or "",r.get("topics") or ""); cur={r["repo"]:k(r) for r in csv.DictReader(open(sys.argv[1]))}; base=({r["repo"]:k(r) for r in csv.DictReader(open(sys.argv[2]))} if os.path.getsize(sys.argv[2]) else {}); [print("\t".join([r,v[0],v[1]])) for r,v in cur.items() if base.get(r)!=v]' "$(DATAFILE)" "$$base" > "$$tmp"; \
	  rm -f "$$base"; \
	  if [ ! -s "$$tmp" ]; then echo "  (nothing changed since last commit)"; rm -f "$$tmp"; exit 0; fi; \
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
	  [ "$$fail" = 0 ] && echo ">> done (commit $(DATAFILE) to mark these as pushed)" || { echo "!! some pushes failed — rerun to retry"; exit 1; }
endef

push:
	$(call APPLY,$(ACCT_A),)
	$(call APPLY,$(ACCT_B),GH_TOKEN=$(TOKEN_B))

create:
	@test -n "$(NEW)" || { echo "usage: make create NEW=repo-name"; exit 1; }
	@echo ">> create $(NEW) (private) on both accounts $(if $(DRYRUN),(dry run),)"
	@$(RUN) $(GH) repo create "$(ACCT_A)/$(NEW)" --private || true
	@$(RUN) env GH_TOKEN=$(TOKEN_B) $(GH) repo create "$(ACCT_B)/$(NEW)" --private || true
	@echo ">> set up local repo at $(REPOS_DIR)/$(NEW)"
	@$(RUN) git init -b main "$(REPOS_DIR)/$(NEW)"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" config user.name "$(GIT_NAME)"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" config user.email "$(GIT_EMAIL)"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote add origin "git@github.com:$(ACCT_A)/$(NEW).git" 2>/dev/null || $(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url origin "git@github.com:$(ACCT_A)/$(NEW).git"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" config --unset-all remote.origin.pushurl 2>/dev/null || true
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url --add --push origin "git@github.com:$(ACCT_A)/$(NEW).git"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url --add --push origin "https://x-access-token:$(TOKEN_B)@github.com/$(ACCT_B)/$(NEW).git"
	@grep -q "^$(NEW)," "$(DATAFILE)" 2>/dev/null || $(RUN) python3 -c 'import csv,sys; csv.writer(open(sys.argv[1],"a",newline="")).writerow([sys.argv[2],"",""])' "$(DATAFILE)" "$(NEW)"
	@echo ">> done (cd $(REPOS_DIR)/$(NEW) & add files; fill $(NEW) desc/topics in $(DATAFILE), then: make push)"

rename:
	@test -n "$(OLD)" -a -n "$(NEW)" || { echo "usage: make rename OLD=old-name NEW=new-name"; exit 1; }
	@echo ">> rename $(OLD) -> $(NEW) $(if $(DRYRUN),(dry run),)"
	@$(RUN) $(GH) repo rename "$(NEW)" -R "$(ACCT_A)/$(OLD)" --yes
	@$(RUN) env GH_TOKEN=$(TOKEN_B) $(GH) repo rename "$(NEW)" -R "$(ACCT_B)/$(OLD)" --yes
	@$(RUN) mv "$(REPOS_DIR)/$(OLD)" "$(REPOS_DIR)/$(NEW)"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url origin "git@github.com:$(ACCT_A)/$(NEW).git"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" config --unset-all remote.origin.pushurl || true
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url --add --push origin "git@github.com:$(ACCT_A)/$(NEW).git"
	@$(RUN) git -C "$(REPOS_DIR)/$(NEW)" remote set-url --add --push origin "https://x-access-token:$(TOKEN_B)@github.com/$(ACCT_B)/$(NEW).git"
	@$(RUN) sed -i "s/^$(OLD),/$(NEW),/" "$(DATAFILE)"
	@echo ">> done (review, then: git add $(DATAFILE) && git commit)"
