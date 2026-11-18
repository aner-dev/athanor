# Agent ntfy reader — attended reads, report-only

**Trigger**: a session needs the alert backlog explained — "check all the ntfy
notifications, give me a summary and tell me if there is something to do".
**Scope**: read the four alert topics and propose next actions. **Not in
scope**: acting on them (a separate track, see [the boundary](#the-boundary)).

Why a separate identity and not the phone token: the phone token is a
capability that ends on one device, and the broker is `deny-all` +
`require-login` (`apps/observability/ntfy/base/server.yaml:25-35`). An agent
lane needs its own credential so either side can be revoked without touching
the other, and so the ACL — not the token — is what limits the blast radius
(convention §2, rule 8).

## The identity

| Field | Value |
| :--- | :--- |
| user | `agent-reader`, role `user` |
| ACL | `ro` on `athanor-critical`, `athanor-system`, `athanor-services`, `athanor-flux` |
| declared in | SOPS `ntfy-server-auth` → `NTFY_AUTH_USERS` / `NTFY_AUTH_ACCESS` |
| token | minted once with `ntfy token add agent-reader`, seated in the host plane `secret/data/host/agent/ntfy-reader` (property `token`) |

The token is **never** in git, never shared with `phone`, and never printed:
`mise run ntfy:agent` reads it into one variable, hands it to `curl` as a
header, and exits. A read-only ACL means a leaked reader token cannot publish
— it cannot page anyone and cannot write to any topic.

Reachability, measured 2026-11-13: the workstation reader uses the portless
`https://ntfy.athanor.local` lane, which answers `200` for `/v1/health` and for
an authenticated `/json?poll=1` read. The `:9444` TCP lane serves a chain
(leaf + `Athanor Homelab Intermediate CA`) that the workstation trust pool
cannot anchor — `curl: (60) unable to get local issuer certificate` — so it
stays the phone's lane, not the agent's. Override with `NTFY_BASE_URL` when the
chain is fixed.

## The session prompt shape

> hey agent, check all the ntfy notifications, give me a summary and tell me if
> there is something to do

That is the whole prompt. Everything below is what the agent then does; it is
deliberately mechanical so the summary is comparable between sessions.

## Reading

1. **Inventory** (contacts no server, needs no credential):

   ```sh
   mise run ntfy:topics
   ```

   ntfy has no topic-inventory API, so this prints the normative list plus the
   in-repo usages of each topic.

2. **One credential window per task, then batch every read into it.** The
   reader never needs the root token: the OpenBao session child carries
   `read` on `secret/data/host/agent/*` for 6h (`agent-session-reader` policy),
   which is exactly this record.

   ```sh
   mise run cluster:bao-session   # 6h child, cached 0600; no pop-up while live
   eval "$(mise run bao:auth)"    # exports it into this shell
   ```

   `bao:auth` serves the live child and only opens the KeePassXC dialog when
   there is none; `bao:auth -- --root` is the sibling that bypasses it.

3. **First read of the window** — the 12h cache (`cache-duration: "12h"`):

   ```sh
   mise run ntfy:agent -- poll athanor-critical all
   mise run ntfy:agent -- poll athanor-system all
   mise run ntfy:agent -- poll athanor-services all
   mise run ntfy:agent -- poll athanor-flux all
   ```

   Output is the broker's JSON lines, one object per message. The wrapper sends
   `poll=1&since=…`: without `poll=1` the `/json` endpoint streams and the
   command waits for the next message instead of returning the backlog.

4. **Incremental reads** — keep the last message id you summarized in the
   session only, and pass it (or a duration) as `since`:

   ```sh
   mise run ntfy:agent -- poll athanor-system 2h
   ```

   No state file, no cursor in the repo: a resumed session re-reads the window.
   That is cheaper than a cursor nobody rotates.

## Output contract

The summary is four things, in this order:

1. **Volume** — messages per topic in the window, and how many are unresolved.
2. **Firing** — alert name, severity, `alertgroup`, and since when. Collapse
   repeats of the same alert into one line, newest first.
3. **Resolved / stale** — anything that resolved inside the window, so a
   long-unresolved alert is visibly different from a fresh one.
4. **Propose next** — a short list, each entry naming the lane it belongs to
   (open a runbook, query the dashboard, file an issue). A proposal, never an
   action.

Shapes, not payloads: alert names, labels, severities and topics are evidence;
message bodies can carry user content, so quote only what the summary needs.

## The boundary

- **Report-only.** Every mutation — ack, restart, publish to `athanor-critical`,
  ACL change — is its own per-operation human authorization
  (`docs/conventions/agent-privileged-ceremonies.md`, ADR-115). The reader
  identity makes this structural: `ro` cannot publish.
- **The 3AM autonomous fix is not this.** It would need an ingress path for the
  agent, a venue that stays awake, and an ADR-amended standing grant; the node
  sleeps overnight by design (ADR-033). Read + summarize + propose is standard
  ChatOps; autonomous repair with standing authority is the novel, restricted
  half, and it has no implementation here.
- **No new engine.** The setup is the existing broker plus one `ro` identity.
  There is no forwarder, no workstation bridge, and no fifth topic: adding one
  is a convention §4 change, not a session decision.

## Verify by effect

```sh
# the identity exists with four read-only rows (FORMA, safe to quote)
kubectl -n ntfy exec deploy/ntfy -c main -- ntfy access agent-reader

# the credential works, end to end, against a topic that has traffic
mise run cluster:bao-session && eval "$(mise run bao:auth)"
mise run ntfy:agent -- poll athanor-system all | head -1
```

A token's existence is proved by the consumer succeeding. `ntfy token list` is
MATERIAL and is never the check — it prints bearer credentials.

## Rotation and removal

Rotating or removing the reader is a convention §4 ceremony: mint/revoke in the
pod, re-seed the host-plane record (`mise run host:seed`, an overwrite also
needs `--rotate`), and verify by effect. The seed is a **write**: the session
child cannot do it, so it needs the root pop-up
(`eval "$(mise run bao:auth -- --root)"`). Removing the identity is a SOPS edit — once
`agent-reader` is in `NTFY_AUTH_USERS` it is a *provisioned* user, so deleting
it from the config deletes it from the database at the next restart
(<https://docs.ntfy.sh/config/>); a CLI `user remove` would simply be
re-provisioned.
