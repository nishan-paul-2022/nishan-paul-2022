# Make Targets

Manages GitHub repo **metadata** (description + topics) across two accounts
(`nishan-paul-2022` and `nishan-paul-hello`) via `assets/repos.csv`.

| Target | What it does |
|--------|--------------|
| `make help` | List the targets. |
| `make pull` | Read `description` + `topics` from account A's repos into `assets/repos.csv`. |
| `make push` | Push CSV rows changed since the last commit to **both** accounts. |
| `make create NEW=name` | Create a private repo on both accounts, a local folder with a dual-push remote, and a blank CSV row. |
| `make rename OLD=old NEW=new` | Rename a repo on both accounts, the local folder, its remotes, and the CSV row. |

## Notes

- `push` diffs the CSV against its last commit, so **commit `repos.csv` after pushing** to mark rows as done.
- Add `DRYRUN=1` to `push` / `create` / `rename` to print commands instead of running them.
- Account B uses `TOKEN_B` (kept in `.env`).
- This syncs metadata only — **not** git content. `make create`/`rename` wire up a dual-push remote, so a normal `git push` sends code to both accounts.
