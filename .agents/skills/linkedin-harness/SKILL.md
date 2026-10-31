---
name: linkedin-harness
description: "Trigger: linkedin jobs search, linkedin company, job search CLI, Easy Apply vs external, li_at cookie, job tracker. Read-only LinkedIn harness: jjuanrivvera/linkedin-cli over Voyager with JSON pipes, pass-backed session, ban-safety defaults, dry-run inspection. Zero applys in this phase."
license: Apache-2.0
allowed-tools: "linkedin read-only verbs (jobs search/get, company get, geo, doctor, version) · --dry-run inspection · jq pipes"
metadata:
  author: athanor-homelab
  version: "1.1"
---

# LinkedIn Harness — read-only first (T4)

You search and inspect. The human applies. This CLI is read-only by construction
(`jobs search/get`, `company get`, `geo`) — the only write-adjacent surface is
`alias set`, blocked by `linkedin agent guard`.
Doctrine: `docs/guides/professional-human-manual.md` (LinkedIn section),
`docs/guides/professional-reference.md` (identity).

## Tool (adopted T4, installed 2026-10-31)

`jjuanrivvera/linkedin-cli` (Go, MIT, unofficial Voyager API): machine-first
output (`-o json|yaml|csv|id`, `--jq`), `--dry-run` prints the exact request
without sending it, ban-safety ON by default (human-paced 3–15s delays, one
request in flight, ~30/day job-detail cap, no retry on throttle/challenge).
Install: `go install github.com/jjuanrivvera/linkedin-cli/cmd/linkedin@latest`.
Binary: `~/.local/bin/linkedin`. Proven: `version` + `doctor` green except
session (human-gated, below).

**Evaluated, rejected phase 1:** `swiftlysingh/lnk` (posts/messages = writes,
2 stars), `yashiels/linkedin-cli` (applies from terminal = writes, 2 stars),
`darwincr/linkedin-cli` (Playwright browser + connect/message writes, heavier),
`bcharleson/linkedincli` (43 cmds incl. posts/messaging/connections),
`Linked-API/linkedin-cli` (SaaS API key, paid third-party — no SaaS doctrine).
Revisit only with a read-only consumer the adopted CLI cannot serve.

## Build vs adopt — why not MCP/browser agents (post-audit note, 2026-10-31)

| Candidate | What it is | Verdict |
|---|---|---|
| `linkedin-mcp-automation` (PyPI v0.1.0b2, MIT) | MCP server: posts, profile edit, job search, Easy Apply via own logged-in browser (patchright) | NOT adopted: beta, writes by tool-call (no `--dry-run`-grade gate), third-party MCP holds the logged session |
| `mcp-server-linkedin` (stickerdaniel, Apache-2.0) | Browser-session MCP (read profiles/companies/postings); Easy Apply only a Discussion #175 proposal, not shipped | CONDITIONAL: read tools only if T5 ever needs browser-driven context; Easy Apply proposal re-evaluated only if it ships + human gates it |
| `job-hunt-agent` (PyPI v0.2.0, deepagents + JobSpy) | Search + tailored-CV subagent (human picks the job — no auto-submit) | NOT adopted: LLM-harness + scraper supply chain (langchain keys, JobSpy ToS surface) for what the assisted-apply loop already does with fewer moving parts |
| AURA class (Zenodo preprint 2026-05-09 + auto-apply repos: CAPTCHA-solving, `logins.csv` passwords, mass-apply) | Fully autonomous application | REJECTED: violates the 0-submit boundary, ToS/ban suicide, credential-storing patterns, zero sovereignty |

Criteria applied: ToS/ban (browser automation + CAPTCHA-solving burns the
account faster than Voyager reads); third-party MCP supply-chain holding a
logged-in session; gates (Go CLI `--dry-run`/consent vs model-invoked tools);
sovereignty (static Go binary vs Python dep trees + browser profiles).
**Standing verdict: Go CLI for read-only. MCP only if T5 needs browser-driven
apply, human-gated per tool.**

## Auth (human-gated, once)

```bash
linkedin auth --cookie-from-browser chrome   # HUMAN runs it: li_at+JSESSIONID → OS keyring
linkedin auth status                          # verify without printing values
linkedin auth logout                          # remove
```

- Agent pattern (same as `BAO_TOKEN`): per-command env from `pass`, never a
  stored export — `LI_AT="$(pass show <path> | tr -d '\n')" linkedin jobs search …`
  inside one command, values never echoed, never in repo, never in skill output.
- Headless fallback documented upstream: `LI_AT` / `JSESSIONID` env directly.

## Read-only ops (the only verbs you run unasked)

```bash
linkedin doctor                       # local checks, no LinkedIn request
linkedin jobs search --keywords "devops junior" --remote --since 7d -o json
linkedin jobs search --keywords sre --job-type F,C --experience 2,3 --all -o id
linkedin jobs get <id> -o json        # workRemoteAllowed, listedAt, applyMethod, description
linkedin company get <slug> --jq '.name'
linkedin geo "Bogota, Colombia"       # place → geoId for --location
linkedin jobs search --keywords go --remote --since 24h --dry-run   # inspect, sends nothing
```

- Saved searches (junior/intern/trainee DevOps/SRE/platform, remoto LATAM primero):
  keep the exact commands in the session, rerun on demand — no daemon, no polling.
- Every `jobs get` counts against the ~30/day cap: batch ids, prefer search-list
  fields, fetch detail only for shortlisted roles.

## Saved-list triage (T5.1 — no CLI verb)

Upstream verified 2026-10-31: this CLI has NO saved/bookmarks verb (only
`jobs search`, `jobs get <id>`, `company get`, `geo`). Do not scrape Saved
with a browser to save 10 minutes — ToS/ban surface for a one-time cleanup
is a bad trade. Procedure, human + agent:

1. **Human (once, ~10 min):** open LinkedIn web → Jobs → Saved, open each
   save, copy the ID from the URL (`linkedin.com/jobs/view/<id>`), hand the
   ID list to the agent.
2. **Agent:** `linkedin jobs get <id> -o json` in a loop, respecting the
   ~30/day job-detail cap (spread across days if needed).
3. **Agent:** filter with jq on `workRemoteAllowed` + `location` +
   `applyMethod`; report keep/discard per ID with one-line reason.
4. **Human:** unsave discards in web UI; survivors go to the tracker, then
   to apply-pack (T9 skill) one by one.

Rule: automate the repeatable (saved searches), by hand the one-off (Saved
cleanup). Heuristic until `jobs get` proves otherwise: `location:<país>`
without explicit "remote/EOR/contractor" ≈ in-country.

## Boundaries (hard, T4+T5)

- **Zero applys in this phase.** No Easy Apply clicks, no external form fills,
  no messages, no connection requests. T5 owns the assisted-apply procedure;
  until then the tracker only records `observado` rows.
- **Ban-safety stays on.** Never raise `--daily-cap`, never script around the
  pacer, never retry a 999/challenge — STOP and tell the human.
- **Residential IP only**, own account, own machine. If the session leaves this
  host, the harness does not follow without a new explicit grant.
- **ToS honesty:** unofficial API, may violate the User Agreement; account
  rate-limit/restriction/ban is a real outcome. Low volume, human-paced, or stop.
