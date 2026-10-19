# ODD Task: GitHub CLI harness — 100% CLI, agent-first, credential classes

**Feature:** `gh-cli-harness`
**Branch:** `feat/gh-cli-harness` (human provides the worktree; branch from `main`)
**Status:** Active — T1–T3 authorized; T4–T8 planned
**Author:** aner

## Objective

Make every GitHub interaction reachable through `gh` by CLI and by agents: open
upstream issues to a standard, read notifications into the cluster ntfy
pipeline, manage the portfolio mirror, and cover the remaining core GitHub
surface — with a credential topology split by blast radius, no web-UI step, and
one normative document plus executable skills.

## Specs (verbatim, user)

- **S1:** "el manejo de tokens y PATs en github se me hace muy cumbersome. Al
  igual que con forgejo selfhosted, preferiría hacer todo mediante cli, tener
  estandares y manuales/guides para que los agentes abran issues y demas
  interacciones necesarias."
- **S2:** "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia'
  de tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es
  poder manejar TODO mediante la CLI y por agentes. Abrir issues en repos
  externos siguiendo estandares y mejores practices, leer notifiaciones e
  integrarlas con mi ntfy alerts pipeline del cluster, y demas funcionalidades
  'core' de github que no estoy teniendo en cuenta. Forgejo selfhosted es mi
  'main' origin, github es un mirror para conseguir trabajo solamente."
- **S3:** "Quiero diseñar el mejor setup posible y long-term focused, no un
  'pequeño fix o workaround'."
- **S4:** "Unificar en .agents/skills/."

## Decision (mechanics — owned by the agent, per S2)

GitHub is not an origin: it is portfolio showcase + upstream issue tracker +
notification source. Credentials split by blast radius, never one broad token:

| Class | Credential | Role | Storage | TTL |
| :--- | :--- | :--- | :--- | :--- |
| C1 human | OAuth (`gh auth login`) | daily use, issues on external repos (an App is not installed there) | credential store | native rotation |
| C2 machine | GitHub App installation token | automation on own repos (labels, releases, PR, mirror metadata) | OpenBao → env | ~1h auto-rotated |
| C3 exception | classic PAT, `notifications` scope ONLY | Notifications API (fine-grained returns a documented 403) | OpenBao → env | 90d + expiry-header check |

A GitHub App cannot open issues on third-party repos nor read a user's
notifications, so C1 and C3 are not redundant with C2. The current broad
`GH_TOKEN` classic PAT is retired to C3 scope.

## Tasks

| ID | Task | Specs | Route | Commit |
| :--- | :--- | :--- | :--- | :--- |
| T1 | `docs/conventions/github-cli-standard.md` — normative: credential precedence, `GH_CONFIG_DIR`, profile isolation, redaction, mirror-only remotes, credential×use-case matrix | S1,S2,S3 | delegated writer | `docs(gh): add GitHub CLI standard` |
| T2 | `scripts/gh-harness.sh` + mise tasks `gh:whoami`, `gh:issue:new`, `gh:notify:poll`; wrapper fixes `GH_CONFIG_DIR`, validates host, redacts errors | S1,S2 | delegated writer | `feat(gh): add gh-harness wrapper and mise tasks` |
| T3 | Skills `.agents/skills/gh-core/`, `gh-issues/`, `gh-notifications/`; fold `gh-ops` into `gh-core` | S1,S2,S4 | delegated writer | `docs(gh): add gh-core, gh-issues, gh-notifications skills` |
| T4 | Provision GitHub App (or fine-grained fallback) + rotation runbook | S2,S3 | — | — |
| T5 | `odd/tasks/github-token-broker.md` — twin of `forgejo-token-broker` (mint/rotate/revoke/verify) | S2,S3 | — | — |
| T6 | Notifications→ntfy CronJob (consumes C3; dedupe by thread id + updated_at) | S2 | — | — |
| T7 | Migrate `tea-core`/`tea-pr-workflow` from `.opencode/skills/` to `.agents/skills/` | S4 | — | — |
| T8 | ADR: "GitHub = mirror/portfolio, credential per blast radius" | S2,S3 | — | — |

## Evidence (route declaration)

Parent exploration, read-only, before any edit:

- `git remote -v` — `forgejo` canonical; `github`, `github-backup`, `origin` mirrors.
- `.agents/skills/gh-ops/SKILL.md` — existing boundary (GH_CONFIG_DIR, mirror PAT, Notifications classic-only).
- `docs/guides/tea-agent-skills.md` — normative-doc pattern to mirror.
- `scripts/tea-forgejo.sh` — wrapper SSOT + PATH-shim pattern to mirror.
- `.opencode/skills/tea-core/SKILL.md`, `tea-pr-workflow/SKILL.md` — skill pattern to mirror.
- `mise.toml:169` `podman:login` — `file =` task pattern.
- `docs/guides/ci/renovate-bot-rationale.md:7-27` — GitHub is portfolio mirror; no `.github/workflows`.
- Engram: #530 (GH_CONFIG_DIR), #647 (gh auth saga, gh-ops), #646/#640 (notifications classic-PAT poller), #840/#855 (Forgejo token broker twin), #458/ADR-075 (no GitHub MCP).

Delegation trigger fired: writer trigger (T1–T3 = 5+ non-trivial files, 3 areas).
Route: one bounded `gentle-ai-worker` with narrow Allowed edit surfaces.

## Acceptance criteria

- A new upstream issue is created and a notification is polled with one mise
  task each, no UI, no token in stdout/argv/git history/Engram.
- The standard names the credential class per use case and forbids the broad
  classic PAT as a daily driver.
- The skills document the flow well enough for an agent to run it unattended.
- `gh-ops` no longer exists as a separate root entry after T3.

## Constraints

- Never print, paste or commit a token; verify by effect, not by reading.
- Remotes: never push feature work or open PRs against `github`,
  `github-backup`, `origin`.
- Repo artifacts in English.

## Log

### L1 (Original Request)
> "el manejo de tokens y PATs en github se me hace muy cumbersome. Al igual que con forgejo selfhosted, preferiría hacer todo mediante cli, tener estandares y manuales/guides para que los agentes abran issues y demas interacciones necesarias. Ya exporte un GH_TOKEN env var con un PAT classic con muchos permissions. Asi que, podrias hacer un read-only explore aca y en internet best practices para crear un 'harness improvement gh cli' setup? busca en engram para ver si ya he pensado y planificado sobre esto"

### L2 (Decision Answers)
> "el objetivo es arquitectonico y ambiguo. Me da igual la 'topologia' de tokens. Esas 'mecanicas' las tenes que decidir vos. El 'core intent' es poder manejar TODO mediante la CLI y por agentes. Abrir issues en repos externos siguiendo estandares y mejores practices, leer notifiaciones e integrarlas con mi ntfy alerts pipeline del cluster, y demas funcionalidades 'core' de github que no estoy teniendo en cuenta. Forgejo selfhosted es mi 'main' origin, github es un mirror para conseguir trabajo solamente."
> Scope: "Quiero diseñar el mejor setup posible y long-term focused, no un 'pequeño fix o workaround'."
> Skills root: "Unificar en .agents/skills/."

### L3 (Authorization)
> Selected "Autorizo: ODD task + T1–T3" — create this document and start the
> standard + wrapper + skills. T4–T6 remain pending in this document.

### L4 (Research Summary)
Official GitHub/CLI sources: `GH_TOKEN` > `GITHUB_TOKEN` precedence; `GH_CONFIG_DIR`
for profile isolation; GitHub recommends fine-grained PATs over classic, classic
only where fine-grained lacks the API (Notifications); GitHub App for long-lived
org automation; `GITHUB_TOKEN` built-in in Actions; env-var tokens are visible in
`/proc/<pid>/environ` and child processes (weaker than the credential store);
`gh auth token` prints the value (forbidden).
