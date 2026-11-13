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

- T1 [ ] S2, S4 — Provision `agent-reader`: distinct user, `ro` on all four topics, token in OpenBao host plane (never shared with `phone`, never in git/transcripts). Needs explicit human auths: SOPS edit (if declarative) + mint/seed. Route: fresh-session, human gates each op (mutation ceremony).
- T2 [ ] S3, S4 — Poll recipe + session prompt (report-only): exact read commands (topic list via `mise run ntfy:topics`, `since=` poll per topic with token header, JSON shape not payloads), summary format, propose-next format, explicit no-auto-fix boundary. Route: fresh-session inline.
- T3 [ ] S4 — Verify by effect against the live firing alert (`CiliumFqdnProxySilent` firing since 2026-11-13T14:30Z): reader lists topics, polls since-ID, observes the firing alert, prints shapes not secrets. Route: fresh-session inline.
- T4 [ ] S1–S5 — Closeout: phone batch status, mirror al día, report; auto-fix follow-up explicitly deferred (separate ODD + ADR amendment). Route: fresh-session inline.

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

## Log

- L1 (user, verbatim, 2026-11-13): "carga la skill y contexto de alerts y guiame en la sub en ntfy."
- L2 (user, verbatim, 2026-11-13): "segun mi orden, ejecuta todo lo pendiente de punta a punta ahora"
- L3 (user, verbatim, 2026-11-13): "osea que la logica es usar 1 solo token y pegarlo al final de todos los topics? eso dice el estandar? no me acordaba! lee el harness y confirmame asi me grabo esto mentalmente y lo aprendo."
- L4 (user, verbatim, 2026-11-13): "ok, identidad lectora dedicada, task fixed."
- L5 (user, verbatim, 2026-11-13): "ok, muy interesante este contexto de produccion envs. Deberiamos spinear otro engine? o con ntfy y el current setup estamos ready?"
- L6 (user, verbatim, 2026-11-13): "respondido estas 3, arma el ODD y crea el worktree, yo ejecuto en sesion fresca, no esta."
- L7 (decision, 2026-11-13): ODD creado por el padre + lane feat/agent-ntfy-reader abierto + doc como commit #1; la ejecución (T1–T4) vive en sesión fresca. Token model: token ⇒ user ⇒ ACL rows ⇒ topics (convention §2; skill "one access token per user"). Sin engine nuevo. Sin auto-fix en este ODD.
