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

A second local fact, found in production use: `gh` reads the OS keyring on
**every invocation**, and every `gh` process is a new Secret Service client.
KeePassXC 2.7 authorises the Secret Service per D-Bus connection
(keepassxreboot/keepassxc#7464; the fix, PR #13610, is still open), and its
own documentation states it verbatim: *"you will be prompted each time
credentials are requested. This is due to `secret-tool` obtaining a new
process id each time it is run."* A keyring-backed agent credential therefore
asks for access on every single command, interrupting every parallel session
that touches GitHub. "Allow always" never was "always": it lasted for the
lifetime of the client process.

## Decision

1. **GitHub is a mirror and a portfolio.** Feature branches, pull requests
   and reviews go to `forgejo` — always. `github`, `github-backup` and
   `origin` consume `main` only, pushed over SSH keys. `gh` auth governs API
   operations and never mirrors. No PR is ever opened against a mirror.

2. **Credentials are split by blast radius, one class one scope set.** No
   credential carries a scope that another class exists to provide.

   | Class | Credential | Role | Storage | TTL |
   | :--- | :--- | :--- | :--- | :--- |
   | **C1** | OAuth (`gh auth login`, browser flow); a classic PAT with `repo` + `read:org` is the accepted fallback when no browser is reachable | the **human's** daily interactive use | credential store (keyring), human profile | 90d, manual rotation |
   | **C1a** | classic PAT, the narrowest scope that opens issues on **third-party** repositories | the **agent** publishing upstream issues | OpenBao → env, agent profile | 90d + expiry check |
   | **C2** | **GitHub App** installation token | automation on our own repositories: labels, releases, PR automation, mirror metadata | OpenBao → env | ~1h, minted per request |
   | **C3** | classic PAT, `notifications` scope **only** | the Notifications API | OpenBao → env | 90d + expiry-header check |

   The broad classic PAT is retired to C3's scope only and is forbidden as a
   daily driver.

3. **Material lives where its consumer can reach it — by failure domain, not
   by product.** A pod in the cluster reads OpenBao (the same failure domain:
   if the consumer runs, the store runs). A process on the host reads OpenBao
   at runtime as well, because the token is machine material and the
   doctrine keeps material in OpenBao only. The human's C1 stays in the
   keyring, because an OAuth token needs a refreshable local store and it is
   a human identity. OpenBao's own root of trust (root token, unseal key)
   stays in the keyring too — the store of the store cannot live in the
   store. A host tool that must work while the cluster is down cannot read
   its credential from OpenBao; we accept that cost knowingly, because the
   cluster-plane forges (Forgejo) are consumed by the cluster itself, and
   the human keeps C1 in the keyring as the always-available path.

4. **The agent path never reads the keyring.** The keyring slot belongs to
   C1 for that account, and a keyring-backed agent credential asks for
   access on every command (§ Context). The harness materialises the agent
   credential from OpenBao and hands it to the child process as an env var,
   with the agent profile forced. A profile that does not own a `hosts.yml`
   entry for the target host is refused, because `gh` would otherwise fall
   back to the keyring credential and cross the profile boundary.

5. **Redaction is a rule, not a habit.** `gh auth token` is never run;
   `hosts.yml` is never hand-edited; a token never appears in argv, stdout,
   a transcript, a log, a commit or Engram. `gh auth status` prints a
   **masked** token line, which is still a credential artefact, so the
   harness strips it. Verification is by **effect** (an HTTP status, a
   returned URL, a named actor), never by printing the value.

6. **Issues are gated and attributed.** Draft → explicit human confirmation
   of repo + title + body → publish. Never auto-publish. The acting account
   is resolved and shown before publishing, and the owner in the returned URL
   is compared with the requested repo, because renames redirect silently.
   The human publishes with C1; an agent publishes with C1a, and the human
   sees which identity is acting before the publish happens.

7. **The CLI is the interface, `gh api` is the escape hatch.** The harness
   does not wrap every command; it provides the pattern, the guardrails and
   `gh api` for everything else. The skills live in one root
   (`.agents/skills/`).

## Consequences

### Positive

- **A leak is bounded by class.** C3 exposes notification reads; C2 exposes
  what the App's permissions grant; C1a exposes upstream issue writing; only
  the human's C1 can reach third-party repositories with full `repo`. No
  credential does all of it.
- **The 90-day PAT is no longer a standing super-credential.** C2 rotates in
  about an hour, by construction.
- **The mirror rule stops being folklore.** It is one normative document
  (`docs/conventions/github-cli-standard.md`) with a capability map, a
  re-verification runbook and a troubleshooting table.
- **The agent surface is auditable.** Every issue publish names the acting
  account; every credential class has a provisioning, rotation and
  revocation ceremony
  (`docs/guides/github-credentials-runbook.md`).
- **The agent stops interrupting the human.** With the credential in
  OpenBao and handed to the child process, no `gh` command reads the
  keyring, so the per-command KeePassXC access dialog disappears from the
  agent path — and the vault's own access-confirmation policy stays
  untouched.

### Negative / Trade-offs

- **Four credentials instead of one.** More ceremony, more places to
  rotate. Accepted: the ceremony is the point.
- **C1 may be a classic PAT.** The browser flow is preferred (an OAuth
  token, refreshable, no secret to manage), but a headless host may only
  have a PAT. It is a fallback, scoped to `repo` + `read:org`, and it lives
  in the keyring.
- **The agent depends on the cluster being up.** The agent's credentials
  come from OpenBao, which is in the cluster: a host tool that must work
  during a cluster outage cannot use them. The human keeps C1 in the
  keyring for that case, and the cluster-plane forges are consumed by the
  cluster itself, so the exposure is narrow.
- **C1a's scope is not yet proven.** GitHub's scope table does not
  enumerate "issues" under any scope, so `public_repo` is the candidate
  narrowest scope, not a verified fact. The runbook carries the probe.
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
- **Cross-repo:** the vault doctrine lives in `~/sysadmin` (ADR-003 Secret
  Service read plane, ADR-006 key file). The OpenBao material store and the
  secret payload contract land with `feat/secrets-payload-contract`
  (ADR-086, not yet on `main`).
- **Governed by:** [ADR-053](053-adr-lifecycle-standard.md),
  [ADR-055](055-adr-governance-standard.md)
