# agent-ntfy-reader — attended agent reads of ntfy alerts (report-only)

An agent-readable path to the four ntfy topics: a dedicated read-only
identity whose token lives in OpenBao, a poll recipe, and a session prompt
shape. Report-only: summarize + propose, never auto-fix. No new engine, no
fifth topic, no token values anywhere.

Status: Active. Date: 2026-11-13. Branch `feat/agent-ntfy-reader` from
`forgejo/main` `723305df`. Delivery: `ask-on-risk`. Test runner: `none
(live verification by effect: topic list + since-poll + firing alert
observed)`. Lane: `live` (reads cluster ntfy; zero cluster mutation).

## Problem

Alerts terminate at a human phone nobody subscribed yet, and agents have no
sanctioned read path: the cluster broker is deny-all + require-login, the
workstation binary manages a local auth DB (trap), and `token list` is
MATERIAL. The wanted behavior: spin up a session and say "hey agent, check
all the ntfy notifications, give me a summary and tell me if there is
something to do". The 3AM autonomous fix is explicitly OUT (new track:
needs ingress, venue, ADR-amended standing grant; node sleeps overnight
per ADR-033).

## Specs

- **S1** Phone batch guidance: "carga la skill y contexto de alerts y guiame en la sub en ntfy". Check: guide delivered (server + user + token, 4 topics, verify with the live firing alert); batch execution stays human.
- **S2** Token model, one token: "osea que la logica es usar 1 solo token y pegarlo al final de todos los topics? eso dice el estandar?" Check: confirmed from the harness — token ⇒ user ⇒ ACL rows ⇒ topics; user `phone` carries one token and four `ro` rows (convention §2 table; skill "one access token per user", upstream note "the ACL on the user is the real scope").
- **S3** No new engine: "Deberiamos spinear otro engine? o con ntfy y el current setup estamos ready?" Check: ready with current setup — poll the cluster broker API with a dedicated ro identity; no forwarder, no PC instance (sleeps nightly), no fifth topic.
- **S4** Attended reads now, auto-fix never in this ODD: "hey agent, check all the ntfy notifications, give me a summary and tell me if there is something to do". Check: session prompt shape + poll recipe land here; any mutation stays per-operation human-gated (ADR-115) and out of scope.
- **S5** Production framing: "no es algo bastante logico e incluso comun en programacion agentica y devops? o seria algo 'nuevo'?" Check: read+summarize+propose = standard ChatOps evolution (used in production); autonomous fix with standing authority = the novel restricted half (industry: gated narrow runbooks only, e.g. the pre-mangle guard).

## Tasks

- T1 [x] S2, S4 — Provision `agent-reader`: distinct user, `ro` on all four topics, token in OpenBao host plane (never shared with `phone`, never in git/transcripts). Done 2026-11-13 two ways, because the live cluster only reconciles `main` (`clusters/athanor/sources/forgejo-git.yaml:9-10`): (a) live CLI ceremony in one shell — `user add --role=user agent-reader` with an `NTFY_PASSWORD_HASH` generated locally and discarded, four `access <topic> ro`, one `token add` captured to a variable, seeded to `secret/data/host/agent/ntfy-reader` property `token` via `host-seed` (create, `-cas=0`, nonce `14300a2e13a8`); (b) declarative half in `apps/observability/ntfy/base/security/ntfy-server-auth.yaml` via `sops set --value-stdin` — `NTFY_AUTH_USERS` 6→7 entries, `NTFY_AUTH_ACCESS` 10→14, differential check: every pre-existing entry survived verbatim, key set unchanged, 4 changed lines (2 values + `lastmodified` + `mac`). No value printed at any point; no KeePassXC dialog appeared (machine-DB path).
- T2 [x] S3, S4 — Poll recipe + session prompt (report-only). Landed as `docs/guides/agent-ntfy-reader.md` (identity, session prompt shape, read commands, output contract, boundary, rotation) + `mise run ntfy:agent` (`mise/tasks/cluster/ntfy-agent`, a credential materializer that reads the token from OpenBao into one variable and hands it to curl — no engine, no state) + one-line pointers from `docs/guides/README.md`, `docs/guides/observability-stack.md`, `apps/observability/ntfy/base/README.md` and `.agents/skills/ntfy/SKILL.md`.
- T3 [x] S4 — Verify by effect, live, 2026-11-13: `ntfy access agent-reader` → 4 `read-only` rows; 20 cached messages read across the four topics; `CiliumFqdnProxySilent` observed **firing** on `athanor-critical` (priority 5, `startsAt=2026-11-13T14:35:00Z`, alertgroup `cilium.fqdn.egress`, namespace `victoriametrics`) — measured `startsAt` is 14:35:00Z, not the 14:30Z in the Problem line; incremental `since=12h` returns 7; guards: unknown topic → 64, missing `BAO_TOKEN` → 2; and a publish attempt to `athanor-critical` with the reader token is **refused 403**, so read-only is structural.
- T4 [x] S1–S5 — Closeout: phone batch status, mirror al día, report; auto-fix follow-up explicitly deferred (separate ODD + ADR amendment).

## Measured drifts found while executing (reported, not silently fixed)

- `:9444` TCP lane does not verify from the workstation: the chain serves `leaf + Athanor Homelab Intermediate CA` and the local pool answers `Verify return code: 20 (unable to get local issuer certificate)`; the portless `:443` lane answers `200` for `/v1/health` and for an authenticated `/json?poll=1` read, so the reader defaults to `:443` and the `cilium#49297 403` note in the skill is stale for this path. The chain/root mismatch is `pki-rotation` class work, unowned here.
- A fifth topic exists: `athanor-commands` (`phone-cmd` `wo` → `zeroclaw-sub` `ro`), documented in `apps/observability/ntfy/base/README.md` and `docs/guides/observability-stack.md` but absent from convention §2 and from the skill's baseline. The skill's "four topics, there is no fifth" and "4 users censused" statements were measurably false (7 users) — corrected in the skill, and both registry tables now say `agent-reader`; the command lane is pointed at from §2 instead of being re-specified there.

## Documentation surface (why this feature touched more than its own guide)

The first cut was incomplete and a review caught it: a new host-plane credential
was created and never registered, and four documents still described the phone as
the alert plane's only consumer. Corrected in the same PR before merge:

| Surface | What it now says |
| :--- | :--- |
| `docs/conventions/host-credential-standard.md` §3/§4/§6 | the read route, `ntfy:agent` as a fifth consumer of the session child (with the policy reason), and the record `secret/data/host/agent/ntfy-reader` in the registry |
| `docs/guides/human-vs-agentic-responsibility-matrix.md` | new row: who mints, who holds, who rotates, what an agent may do |
| `docs/conventions/ntfy-topics-and-auth.md` §2/§4 | subscriber enumeration and the runbook step both name the reader, and record that its token is not in `NTFY_AUTH_TOKENS` |
| `docs/guides/alerts-pipeline.md` | the sink has two consumers; the diagram carries the report-only edge |
| `.agents/skills/alerts-pipeline/SKILL.md` | consumer row for the attended lane |
| `.agents/skills/ntfy/SKILL.md` | subscriber row and decision gate cover both subscribers |

Two things the audit settled about this repo's own practice, so nobody re-derives
them from scratch:

- **There is no general ADR threshold.** ADR-053/055 govern lifecycle and
  metadata only; the threshold appears as per-topic negations ("no ADR:
  convention-owned"). Precedent is unambiguous: `phone` and `zeroclaw-sub` — both
  consumer identities — have **no ADR**; only the plane and the transport do
  (ADR-111, ADR-118, ADR-124). A per-subscriber ADR would be inflation.
- **Nothing in CI enforces any of this.** `pr-gate.yaml` runs ADR lint only when
  `docs/adr/` changed, and `check-vocabulary.sh` / `check-odd-plan.sh` are not
  wired into any workflow. An unregistered credential and doctrine that
  contradicts the system both merge green.

What the audit did find is a decision nobody recorded — whether an autonomous
process is a legitimate standing consumer of the alert plane, and where the repair
boundary sits with its revisit conditions. That is an ADR, delivered separately so
that reviewing a working lane is not entangled with reviewing a standing decision.

## Command chains (fresh session; read-only unless marked CEREMONY)

Chain A — read-only proofs (no credential values):
```
mise run ntfy:topics
kubectl -n ntfy exec deploy/ntfy -c main -- ntfy user list
kubectl -n ntfy exec deploy/ntfy -c main -- ntfy access agent-reader
kubectl -n ntfy exec deploy/ntfy -c main -- ntfy --version
```
Éxito: `agent-reader` exists with 4 `ro` rows; version matches pinned image.

Chain B — poll recipe (token from OpenBao into ONE process env, never printed):
```
# TID=$(last seen id per topic, kept in session only)
curl -s -H "Authorization: Bearer $NTFY_TOKEN" 'https://ntfy.athanor.local/athanor-system/json?since=<TID>'
# summarize: counts per topic, firing vs resolved, propose-next; shapes, never payloads verbatim beyond what's needed
```
Regla: el token muere con el proceso (`unset` al cerrar); ningún valor en logs, docs o Engram.

Chain C — CEREMONY (solo con autorización explícita por operación, humano presente):
```
# 1. mint/seed del token agent-reader (scope exacto: ro 4 topics, un solo token para el usuario)
# 2. SOPS edit si la identidad va declarativa (tablas de la convención)
# 3. revoke/rotate solo con su propio ack
```

## Delivery

Strategy `ask-on-risk`, no slicing needed: measured against the branch point
`forgejo/main` the slice is 4 commits / 388 authored changed lines across 10
files (`git diff --numstat forgejo/main...HEAD`). Note for anyone re-measuring:
the harness line-count warning compares against the LOCAL `main`, which is a
read-only mirror and sits behind `forgejo/main` (ADR-087), so it reports
thousands of lines that belong to already-merged PRs. The honest base is
`forgejo/main`.

## Log

- L1 (user, verbatim, 2026-11-13): "carga la skill y contexto de alerts y guiame en la sub en ntfy."
- L2 (user, verbatim, 2026-11-13): "segun mi orden, ejecuta todo lo pendiente de punta a punta ahora"
- L3 (user, verbatim, 2026-11-13): "osea que la logica es usar 1 solo token y pegarlo al final de todos los topics? eso dice el estandar? no me acordaba! lee el harness y confirmame asi me grabo esto mentalmente y lo aprendo."
- L4 (user, verbatim, 2026-11-13): "ok, identidad lectora dedicada, task fixed."
- L5 (user, verbatim, 2026-11-13): "ok, muy interesante este contexto de produccion envs. Deberiamos spinear otro engine? o con ntfy y el current setup estamos ready?"
- L6 (user, verbatim, 2026-11-13): "respondido estas 3, arma el ODD y crea el worktree, yo ejecuto en sesion fresca, no esta."
- L7 (decision, 2026-11-13): ODD creado por el padre + lane feat/agent-ntfy-reader abierto + doc como commit #1; la ejecución (T1–T4) vive en sesión fresca. Token model: token ⇒ user ⇒ ACL rows ⇒ topics (convention §2; skill "one access token per user"). Sin engine nuevo. Sin auto-fix en este ODD.
- L8 (user, verbatim, 2026-11-13): "ejecutá odd/tasks/agent-ntfy-reader.md"
- L9 (decision, 2026-11-13): ruta T1 = **CLI ahora + SOPS declarativo**, elegida por el humano entre tres opciones. Motivo: el cluster vivo reconcilia sólo `main`, así que sin mutación CLI la identidad no existe en producción y T3 no se puede cerrar; la declaración en SOPS queda como verdad durable y el startup sync upsertea los mismos valores. Evidencia upstream que fijó el formato: `auth-users` = `<username>:<password-hash>:<role>` (3 campos, bcrypt) y `auth-access` = `<username>:<topic>:<access>` — el "formato token-only de 2 campos" citado en `odd/tasks/ntfy-feat.md` no está documentado y se descartó. Un usuario creado por CLI y luego declarado pasa a *provisioned*, y quitarlo de la config lo borra del DB en el próximo restart.
- L10 (user, verbatim, 2026-11-13): "esto requiere documentacion deeply, no necesita ADR? docs/conventiosn? un updatre de la skill del alerts pipeline ?Hace explore y analysis de todo eso, creo que falta documentacion en este PR."
- L11 (decision, 2026-11-13): la audit separó dos cosas y el humano eligió entregarlas por separado — (a) los seis defectos de registro/prosa van en el PR #457; (b) el ADR del consumidor agente y del borde del auto-fix va en su propio PR, porque el Status de un ADR es una decisión del humano y no un artefacto de implementación. Hallazgos que fundamentaron la decisión: no existe umbral general de ADR en el repo; ninguna identidad consumidora previa (`phone`, `zeroclaw-sub`) tiene ADR; CI no valida prosa ni registros de credenciales.
