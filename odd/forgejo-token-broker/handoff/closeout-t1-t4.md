# Handoff — forgejo-token-broker T1–T4 close-out (2026-10-24, branch `feat/forgejo-token-broker`)

Session executed the full authorized plan (T1–T4) inline; no subagents
available in this runtime. Next session: resume at "mint real" — needs an
explicit human order to create tokens (L1 prohibition still in force).

## Per-task verdict

- **T1** (explore API + tea auth, read-only): DONE. Evidence in plan L2:
  `POST /users/:name/tokens` needs human-password Basic auth (token-as-password
  rejected, forgejo#9070); server-side `generate-access-token -u -t --scopes
  --raw` verified live via `kubectl exec` `--help`; no token TTL in docs read
  (assumed absent); logins `codeberg`/`local`/`athanor` measured with read-side
  probes (`athanor`: read:user+repository+issue; `local`: no read:user, repo+issue
  read OK, write:issue absent — matches the #133/#134 failure).
- **T2** (fail-fast helper): DONE, commit `0cf9a33a`
  (`scripts/tea-check-scopes.sh` + `.manifest` + `tea:check-scopes` stanza).
  `bash -n` PASS, `shellcheck -S style` PASS (one info SC2295 fixed, amended).
  Live: `athanor+read:issue` → exit 0; `local+write:issue` → exit 1 with remedy.
  One junk file (`simple`, from an early `-o simple` probe) created and removed.
- **T3** (ephemeral-mint design, no real mint): DONE, commit `e82b9d3e`
  (`docs/conventions/forgejo-token-lifecycle.md`). Human decision in plan L4:
  bounded server-side with sunset (10 clean sessions → re-evaluate). Seed matrix:
  `write:issue` via (b), `write:repository` via (a) only. Mint path (b) bounds,
  audit rule (metadata-only), and prohibitions all in the convention doc.
- **T4** (helper in skill + guide, additive): DONE, commit `fe77d113`
  (12+/0-: gate row + step 11 in `tea-core`, troubleshooting row in guide).

## State for next session

- Branch `feat/forgejo-token-broker`: 4 commits over `8e1e63a2`
  (`4522f0a6` plan, `0cf9a33a` T2, `e82b9d3e` T3, `fe77d113` T4). Private, no
  upstream. `forgejo/main` at `a01ff94b` — run
  `scripts/check-base-integrity.sh --base forgejo/main --all` before any push.
- Untracked pre-existing (not ours, untouched):
  `docs/conventions/gateway-tcp-workaround.md`,
  `.opencode/skills/cilium-gateway-workaround/`.
- Open: real-mint order (human), swagger TTL verification (assumed absent),
  `tea` env-var consumption check (L2-g), `athanor-ci` ntfy topic creation
  (decided, not created — belongs to the separate self-healing ODD), stale
  "no athanor" claims in `tea-core`/guide (lateral, other track's docs).
- Sunset counter: 0/10 clean sessions (count `tea:check-scopes` green runs
  with no new scope required, record in plan Log).
