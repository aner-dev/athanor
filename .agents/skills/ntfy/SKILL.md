---
name: ntfy
description: >
  Trigger: ntfy, ntfy topic, push notification missing, ntfy user, ntfy token,
  alert not on the phone, athanor-critical, athanor-system, athanor-services,
  athanor-flux. Agentic usage guide for every ntfy command an agent legitimately
  runs against the athanor broker — in-pod CLI, read-only vs mutating split,
  topic routing, the token MATERIAL boundary, and verification by effect. Use
  when a task touches `apps/observability/ntfy/`, `mise run ntfy:topics`, a
  missing phone alert, or an ntfy user/ACL question.
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

# ntfy

You operate the single self-hosted ntfy broker (`ntfy` namespace, one
Deployment, SQLite on a PVC). Topic naming, the auth model, and the credential
table belong to `docs/conventions/ntfy-topics-and-auth.md`; the workload's
topology, CNP lanes, and storage rationale belong to
`apps/observability/ntfy/base/README.md`. When doctrine and this skill
disagree, doctrine wins and this skill gets fixed.

## Activation Contract

Apply when the task involves a notification topic, an ntfy user/ACL/tier, a
token question, or an alert that did not reach the phone. Every claim here was
measured live on 2026-11-11 (ntfy 2.31.0, 4 users censused) or carries a
`file:line`. A section that cannot answer its question does not belong here.

## Hard Rules

- **Read-only is free, mutation is a ceremony.** `user list`, `access <user>`,
  `tier list`, `--version`, `--help`, `/v1/health`, `/metrics` run any time.
  Every write needs **explicit per-operation human authorisation first** —
  naming the user, the topic, and the permission — before the command runs.
- **`ntfy token list` is MATERIAL and is never run by an agent.** Any `ntfy
  token` output is credential material: never printed, logged, pasted, or
  committed. No "just listing" exception.
- **Provisioned identities are declarative, not CLI.** `flux-producer`,
  `vma-producer`, `phone`'s ACL and the producer tokens arrive from the
  SOPS-encrypted `ntfy-server-auth` Secret (`NTFY_AUTH_USERS/_ACCESS/_TOKENS`,
  `helm-release.yaml:104-119`). A CLI `user`/`access` write against a
  provisioned identity is reverted by the next startup sync — the edit belongs
  in SOPS plus the convention's tables, never in `user.db`.
- **Never invent a topic.** Five exist: the four alert topics below and the
  alert-free `athanor-commands` command lane. Adding another is a docs change
  (`docs/conventions/ntfy-topics-and-auth.md` §4 runbook), recorded there
  first, with an ACL entry in SOPS and rows in both registry tables.
- **The metrics lane is absent from the workload CNP on purpose.**
  `ccnp-metrics-target-ingress` already admits `vmagent` and
  `prometheus-blackbox-exporter` into every metrics target; a local lane would
  be dead weight. Never "fix" that gap, and never add an `Authorization` to
  the scrape (`apps/observability/ntfy/base/observability/scrape-service.yaml` — `/metrics` is
  anonymous by design).
- **Verify by effect, never by reading a credential.** Health endpoint, metric
  values, delivery on the device, `Ready=True` conditions.

## Access: the CLI lives in the pod

Every **server** command goes through the single container of the Deployment:

```sh
kubectl -n ntfy exec deploy/ntfy -c main -- ntfy <args>
```

A workstation `ntfy` binary **is** on PATH (aqua-backed, `2.37.2`, not pinned
in this repo's `mise.toml`) — and that is the trap, not a convenience: its
`user`/`access`/`token` subcommands manage a **local** `--auth-file` (default
`/var/lib/ntfy/user.db`), not the server's SQLite on `ntfy-data-pvc`. A local
run proves nothing about the cluster, can mint a stray local auth DB, and its
`--help` describes `2.37.2` while the server runs `2.31.0` — read help **in the
pod**, never locally. The local binary is a client only (`publish`/`subscribe`),
never an admin surface.

Verified live 2026-11-11: `kubectl -n ntfy get deploy` → `ntfy 1/1 1 1 19d`,
and the pod template carries exactly one container, `main`. The binary is the
pinned image `docker.io/binwiederhier/ntfy:v2.31.0`
(`apps/observability/ntfy/base/helm-release.yaml:49-50`), so in-pod `ntfy --version` → `ntfy version
2.31.0` is the pin check, not decoration. The pod runs `ntfy serve` (`args:
["serve"]`) and reads `/etc/ntfy/server.yml` from the `ntfy-config` ConfigMap.

In-cluster consumers address `http://ntfy.ntfy.svc.cluster.local:8080`; the
UI/API hostname `ntfy.athanor.local` is on the internal Cilium Gateway, with
`https://ntfy.athanor.local:9444` as the working TCP-bypass lane
(`apps/observability/ntfy/base/server.yaml:1-12`). Producers never use the hostname — they use the
ClusterIP service.

## Read-only vs mutating

**Read-only, agent-runnable any time** (verified against `ntfy --help` and
`ntfy user --help` on 2.31.0):

| Command | Reading |
| :--- | :--- |
| `ntfy user list` (alias `ntfy access` — identical output) | Users, roles, tiers, topic ACLs |
| `ntfy access <user>` | One user's ACL rows |
| `ntfy tier list` | Tiers (empty output = none defined) |
| `ntfy --version`, `ntfy <cmd> --help` | Version, subcommand inventory |

**Explicit per-operation human authorisation first:**

- `ntfy user add|remove|change-pass|reset-pass|change-role|change-tier`
- `ntfy access <user> <topic> <permission>` and `ntfy access --reset [user [topic]]`
- `ntfy tier add|change|remove`
- `ntfy token add|remove` (and `token generate`, which prints a token-shaped value)
- `ntfy publish|pub|send` — a write, and on `athanor-critical` it rings the
  phone at priority 5. Never a "quick test" without authorization.

No speculative minting: a token is created only for a named recipient and a
named purpose, under that authorisation.

**Three false readings to never repeat.**

1. **The local `ntfy` binary is not the server CLI.** `ntfy user list` on the
   workstation reads the local default auth file and answers either an empty
   list or a file error; neither is a cluster reading. Server state is only
   ever the in-pod command above.
2. **`ntfy user access` does not exist.** It answers `No help topic for
   'access'` and exits `3` (live, 2.31.0). The ACL read is `ntfy access`
   (all users) or `ntfy access <user>` (one user). Reading the failure as
   "the ACL database is broken" is the wrong diagnosis.
3. **`ntfy tier list` printing nothing is a reading, not an error.** No tiers
   are defined on this server and every user shows `tier: none`; default
   limits apply. Same for a topic hunt: there is **no `ntfy topic` command** —
   ntfy has no topic-inventory API, which is exactly why
   `mise run ntfy:topics` (`scripts/ntfy-topics.sh`, mise.toml) exists: it
   prints the normative list plus in-repo usages, contacts no server, and is
   read-only.

## Diagnosis without printing MATERIAL

**MATERIAL — never run, never echo:**

- `ntfy token list` (all users) and `ntfy token list <user>`: prints token
  values, which are full-access bearer credentials for that account.
- `ntfy token add <user>`: prints the new bare token on stdout. If the
  operation was authorised, capture it **once** inside that same process and
  emit a placeholder (`<token>`); never a second call, never a log line.
- `ntfy token remove <user> <token>`: needs the token **value in argv**,
  where it lands in shell history and process listings. Treat deletion of a
  provisioned token as a SOPS edit, not a CLI call.
- `ntfy user reset-pass <user>`: prints a password-reset **link**, which is a
  time-limited bearer credential. Same boundary as a token.
- `ntfy user hash`: prints a password hash. Credential material.
- `NTFY_PASSWORD=… ntfy user add|change-pass`: the upstream script form. Use
  the env form inside one authorised process — never `-p <password>` in argv.
- Secret payloads: `ntfy-server-auth` (SOPS, `NTFY_AUTH_TOKENS`), `ntfy-auth`
  and `ntfy-webhook-auth` (bearer headers). Key **names** only, via
  `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'`; never
  `-o jsonpath='{.data}'` or `custom-columns='X:.data'`, which print values.

**FORMA — safe to read and quote:** usernames, roles (`admin`/`user`), tier
names, topic names, permission verbs (`read-only`/`write-only`/`read-write`),
and the anonymous `*` row. `ntfy user list` output is FORMA in full.

`kubectl -n ntfy logs deploy/ntfy --tail=N` is safe for server state (JSON
lines, `log-format: json`) but carries **message bodies**, which are user
content — quote the shape, not the payload.

## Consumer lane (attended, report-only)

Reading the alert backlog from a session is a credential read, not an admin
operation: one `eval "$(mise run bao:auth)"` per shell, then
`mise run ntfy:agent -- poll <topic> [since]` per topic. The identity is
`agent-reader` (role `user`, `ro` on the four alert topics), its token lives in
the host plane at `secret/data/host/agent/ntfy-reader` and is never shared with
`phone`. The recipe, the output contract and the report-only boundary live in
`docs/guides/agent-ntfy-reader.md` — this skill owns the admin surface, that
guide owns the consumption path.

## Topic routing

Pick the topic by **blast radius**, never by producer or alert name. Four
topics exist; the four below plus the alert-free command lane.

| Blast radius | Topic | Producer identity | ACL |
| :--- | :--- | :--- | :--- |
| `severity=critical`, page-worthy in seconds | `athanor-critical` | `vma-producer` | `wo` |
| infrastructure / security / networking / storage | `athanor-system` | `vma-producer` | `wo` |
| application (Forgejo, Miniflux, …) | `athanor-services` | `vma-producer` | `wo` |
| Flux / GitOps reconciliation events | `athanor-flux` | `flux-producer` | `wo` |
| *subscribers* (the phone, the attended `agent-reader` lane) | all four | `phone`, `agent-reader` | `ro` |

Routing is encoded in the VMAlertmanager routes, not in topic names
(`infrastructure/…/alerts/alerts-manager-ntfy.yaml`): `severity=critical` and
`sloth_severity=page` → `ntfy-critical`; `alertgroup=~"infrastructure|security|
networking|storage"` → `ntfy-system`; `alertgroup=apps` and
`sloth_severity=ticket` → `ntfy-services`; default receiver `ntfy-system`.
Flux uses a `generic` Provider straight at `/athanor-flux`. Severity and tags
ride in the receiver URL query (`?priority=…&tags=…&title=…`) — **severity is
a message property, never part of the topic name**.

Known deviation, carried deliberately: the always-firing heartbeat posts to
`athanor-system` with `priority=1&tags=heartbeat` instead of a dedicated
topic, because a new topic needs a SOPS ACL edit the repository cannot make.
Do not "clean this up" from the CLI.

## Verification by effect

| Command class | Concrete proof | Measured baseline |
| :--- | :--- | :--- |
| `user list` / `access` | Rows match `NTFY_AUTH_USERS`/`_ACCESS` in SOPS and convention §2 | 2026-11-13, seven users + anonymous: `aner` (admin, all topics), `flux-producer` (`wo athanor-flux`), `phone` (`ro` on the four alert topics), `vma-producer` (`wo` on the three metric topics), `phone-cmd` (`wo athanor-commands`), `zeroclaw-sub` (`ro athanor-commands`), `agent-reader` (`ro` on the four alert topics), `*` (anonymous, no permissions) |
| `access <user>` | Same rows, scoped to one identity | `access phone` → 4 `read-only` rows |
| `tier list` | Empty output ⇒ no tiers, default limits | Empty; every user `tier: none` |
| `--version` (in-pod) | Equals the pinned image tag | `ntfy version 2.31.0` vs `tag: v2.31.0` |
| Health (in-pod) | `sh -c 'wget -qO- http://127.0.0.1:8080/v1/health'` | `{"healthy":true,"role":"active"}` |
| Metrics (in-pod) | `sh -c 'wget -S -qO /dev/null http://127.0.0.1:8080/metrics'` | `HTTP/1.1 200 OK`, anonymous, no credential |
| Scrape health | `up{job="ntfy"}` and `probe_success{job="blackbox-ntfy"}` (via `observability-query`) | Recorded in `apps/observability/ntfy/base/README.md` (`job=ntfy` up, probe `1`); not re-measured 2026-11-11 |
| Delivery | The message arrives on the phone / on the topic's subscribers | Recorded: Flux `Alert`/`Provider` `Ready=True`, resolved VM notification delivered; device proof is a pending human step |
| Pod/rollout | `kubectl -n ntfy get deploy ntfy` | `1/1`, `AVAILABLE 1` |

A publish is proved by the message arriving, never by reading the token that
authorised it. A token's existence is proved by the consumer succeeding, never
by `token list`.

## Decision Gates

| Situation | Gate |
| :--- | :--- |
| Need a user or ACL for a new producer | Edit SOPS `ntfy-server-auth` (`NTFY_AUTH_*`) + convention §2 tables. Do not CLI-write a provisioned identity. |
| Need a subscriber credential (phone, agent reader) | Phone: human-lane `token add phone` under explicit authorisation; placeholder output only. Reader: mint with `ntfy token add agent-reader`, seed the host-plane record with `mise run host:seed` (stdin, never argv), verify by a successful poll — never `ntfy token list`. |
| Tempted to read tokens | Stop. `token list` is MATERIAL — there is no read-only use of it. |
| Need a new topic | Convention §4 runbook first (name → ACL in SOPS → producer pointer → both registry tables → subscribe → prove). No CLI, no fifth topic. |
| "Which topics exist?" | `mise run ntfy:topics` (read-only, no server contact). No `ntfy topic` command exists. |
| Alert did not arrive | Walk the lane: CNP ingress lane → receiver/Provider URL → `up{job="ntfy"}` → device. Never start by rotating a credential. |
| Any mutation looks necessary | Stop and get explicit per-operation authorisation naming user, topic, permission. |

## Execution Steps

1. Confirm the object: `kubectl -n ntfy get deploy` → `ntfy` `1/1`. A wrong
   path (`apps/ntfy/`) or a wrong container name is the first false start; the
   workload lives at `apps/observability/ntfy/`, container `main`.
2. Read state with the read-only class: `user list`, `access <user>`,
   `tier list`, `--version`. Quote FORMA only.
3. Compare against `docs/conventions/ntfy-topics-and-auth.md` §2 (actor → role
   → ACL). A drift is a SOPS problem, not a CLI problem.
4. Routing question → the blast-radius table, then `mise run ntfy:topics` for
   the in-repo usages. Never invent a topic.
5. Delivery failure → check the CNP ingress lanes in
   `apps/observability/ntfy/base/networking/cnp.yaml`: Flux `notification-controller` SA (ns
   `flux-system`), `cilium-envoy` (ns `kube-system`), `vmalertmanager` (ns
   `victoriametrics`), the `payload-audit` CronJob (ns `external-secrets`),
   plus the `ingress`/`world`/`host` entity hops for the Gateway lanes. Then
   the receiver URL, then `up{job="ntfy"}`.
6. Only then propose a mutation, naming the operation and its authorised
   scope; prefer the declarative path (SOPS) whenever the identity is
   provisioned.
7. Report by effect: command → observed output shape, and the credential never
   included.

## Output Contract

Return: namespace/workload evidence (`deploy/ntfy` state, `ntfy --version`),
the read-only readings quoted in FORMA shape, the topic chosen with its blast
radius, the MATERIAL statement (what was deliberately not read and why), the
mutation proposed or performed with its authorisation scope, and the
verification-by-effect result (health, metric, or delivery). Placeholders
(`<token>`) only — never a value.

## References

- `docs/conventions/ntfy-topics-and-auth.md` — topic naming, auth model, the
  actor→ACL table, and the §4 add-a-topic runbook. Wins on doctrine.
- `apps/observability/ntfy/base/README.md` — topology, CNP lanes, storage,
  phone matrix, producers.
- `apps/observability/ntfy/base/server.yaml` — `deny-all`, `require-login`,
  signup off, `auth-file`, metrics.
- `apps/observability/ntfy/base/networking/cnp.yaml` — the ingress lanes and
  the deliberately absent metrics lane.
- `…/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` —
  route matchers and receiver URLs (the routing source of truth).
- `scripts/ntfy-topics.sh` / `mise run ntfy:topics` — canonical topic list and
  in-repo usages, read-only.
- `docs/guides/alerts-pipeline.md`, `docs/guides/observability-stack.md` — the
  alerting path and the producer→topic map.
- `observability-query` skill — reading `up{job="ntfy"}` and probe metrics.
