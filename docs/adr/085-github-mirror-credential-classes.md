# ADR-085: GitHub as Mirror and Portfolio, Credentials by Blast Radius

## Status

**Proposed**

- **Date:** 2026-10-19
- **Deciders:** Aner
- **Technical Domain:** Security / Secrets / PKI (also GitOps / Flux, Workflows)

## Context

GitHub entered this repo as a **mirror**, not as an origin, and it stayed
that way by accident of history rather than by decision:

| Remote | URL | Role |
| :--- | :--- | :--- |
| `forgejo` | `ssh://git@forgejo.athanor.local:2222/forgejo_admin/athanor.git` | canonical |
| `github` | `git@github.com:aner/homelab.git` | portfolio mirror |
| `github-backup` | `git@github.com:aner-dev/homelab.git` | backup mirror |
| `origin` | `git@codeberg.org:aner/homelab.git` | mirror |

The CI lives in `.forgejo/workflows/`; there is no `.github/workflows` at all
(`docs/guides/ci/renovate-bot-rationale.md`). GitHub therefore serves exactly
three roles: **portfolio showcase**, **upstream issue tracker**, and
**notification source**. It is not a place where work is pushed or reviewed.

The credential side was the opposite of a decision. The first GitHub
interaction from an agent shell was a **broad classic PAT exported as
`GH_TOKEN`** — every permission the UI offered, carried by every process and
child process that inherited the environment. Three problems compounded:

1. **No blast-radius split.** One credential opened issues, read
   notifications, and could rewrite CI files. A leak of any kind leaked all
   of it, for the PAT's whole lifetime.
2. **No verification path.** The token lived in an env var, so the only way
   to confirm it worked was to use it — and the only way to inspect it was
   to print it, which is exactly what must never happen.
3. **No doctrine.** "Use `gh`" was folklore in a skill file, with no
   statement of which remotes accept pushes, which scopes are allowed, or
   what an agent may do unattended.

Two upstream facts shape the design (both verified against the sources, not
inferred):

- **A GitHub App cannot open issues on third-party repositories and cannot
  read a user's notifications.** There is no App-shaped substitute for those
  two capabilities.
- **The Notifications API rejects fine-grained tokens** with a documented
  403, diagnosable by the `github_pat_` (fine-grained) vs `ghp_` (classic)
  prefix.

And one local fact, discovered while building the harness: `gh` stores a
keyring token under `(service "gh:<host>", account)` — upstream
`keyring.Set(keyringServiceName(hostname), username, token)`. The keyring
holds **one credential per (host, account)**, so a second login for the same
account overwrites the first, and an agent profile with no `hosts.yml` entry
silently falls back to the keyring credential for that host.

## Decision

1. **GitHub is a mirror and a portfolio.** Feature branches, pull requests
   and reviews go to `forgejo` — always. `github`, `github-backup` and
   `origin` consume `main` only, pushed over SSH keys. `gh` auth governs API
   operations and never mirrors. No PR is ever opened against a mirror.

2. **Credentials are split by blast radius, one class one scope set.** No
   credential carries a scope that another class exists to provide.

   | Class | Credential | Role | Storage | TTL |
   | :--- | :--- | :--- | :--- | :--- |
   | **C1** | OAuth (`gh auth login`, browser flow); a classic PAT with `repo` + `read:org` is the accepted fallback when no browser is reachable | daily interactive use; issues on **external** repositories | credential store (keyring), human profile | 90d, manual rotation |
   | **C2** | **GitHub App** installation token | automation on our own repositories: labels, releases, PR automation, mirror metadata | OpenBao → env | ~1h, minted per request |
   | **C3** | classic PAT, `notifications` scope **only** | the Notifications API | OpenBao → env | 90d + expiry-header check |

   The broad classic PAT is retired to C3's scope only and is forbidden as a
   daily driver.

3. **The agent credential never lives in the keyring.** The keyring slot
   belongs to C1 for that account; the agent's credential reaches the
   process as an env var from OpenBao (or, for a file-backed case, in the
   agent profile with `--insecure-storage`). A profile that does not own a
   `hosts.yml` entry for the target host is refused, because `gh` would
   otherwise fall back to the keyring credential and cross the profile
   boundary.

4. **Redaction is a rule, not a habit.** `gh auth token` is never run;
   `hosts.yml` is never hand-edited; a token never appears in argv, stdout,
   a transcript, a log, a commit or Engram. `gh auth status` prints a
   **masked** token line, which is still a credential artefact, so the
   harness strips it. Verification is by **effect** (an HTTP status, a
   returned URL, a named actor), never by printing the value.

5. **Issues are gated and attributed.** Draft → explicit human confirmation
   of repo + title + body → publish. Never auto-publish. The acting account
   is resolved and shown before publishing, and the owner in the returned URL
   is compared with the requested repo, because renames redirect silently.

6. **The CLI is the interface, `gh api` is the escape hatch.** The harness
   does not wrap every command; it provides the pattern, the guardrails and
   `gh api` for everything else. The skills live in one root
   (`.agents/skills/`).

## Consequences

### Positive

- **A leak is bounded by class.** C3 exposes notification reads; C2 exposes
  what the App's permissions grant; only C1 can reach third-party
  repositories. No credential does all three.
- **The 90-day PAT is no longer a standing super-credential.** C2 rotates in
  about an hour, by construction.
- **The mirror rule stops being folklore.** It is one normative document
  (`docs/conventions/github-cli-standard.md`) with a capability map, a
  re-verification runbook and a troubleshooting table.
- **The agent surface is auditable.** Every issue publish names the acting
  account; every credential class has a provisioning, rotation and
  revocation ceremony
  (`docs/guides/github-credentials-runbook.md`).

### Negative / Trade-offs

- **Three credentials instead of one.** More ceremony, more places to
  rotate. Accepted: the ceremony is the point.
- **C1 may be a classic PAT.** The browser flow is preferred (an OAuth
  token, refreshable, no secret to manage), but a headless host may only
  have a PAT. It is a fallback, scoped to `repo` + `read:org`, and it lives
  in the keyring.
- **C3 cannot be brokered.** It is not derived from the App, so the token
  broker (`odd/tasks/github-token-broker.md`) does not cover it; it stays a
  90-day credential with an expiry-header check.
- **The in-cluster poller is not shipped yet.** It needs the `src/` lane
  (ADR-074), a base image that exists, and two secret planes that have not
  landed. Tracked in `odd/tasks/gh-cli-harness.md` (T6b).

## Related ADRs

- **Repository / GitOps posture:** [ADR-001](001-repository-structure.md)
  (Proposed — repository structure and GitOps strategy)
- **Secrets plane:** [ADR-029](029-sops-over-eso-openbao-for-alerting-path-observability.md)
  (Accepted — SOPS over ESO/OpenBao for the alerting path),
  [ADR-048](048-openbao-secrets-path-standardization.md) (Accepted — namespace isolation for KVv2 paths)
- **First-party code lane:** [ADR-074](074-monorepo-src-lane.md) (Proposed —
  `src/` is the only home for first-party app code; Flux never sees it)
- **Agent identity precedent:** [ADR-080](080-agent-observer-read-only-access.md)
  (Proposed — read-only observer identity for AI agents)
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md),
  [ADR-055](055-adr-governance-standard.md)
