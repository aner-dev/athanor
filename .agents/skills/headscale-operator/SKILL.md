---
name: headscale-operator
description: >
  Trigger: headscale, tailnet, preauthkeys, approve-routes, list-routes, exit
  node, subnet router, tag:exit, tag:router. Headscale operator for the athanor
  homelab — run the server CLI in-pod, resolve numeric IDs, mint and approve
  without leaking a key, and enroll per the tailnet posture. Use when a task
  touches `apps/headscale/`, `tailscale up`, node enrollment, route approval,
  or `tag:exit`/`tag:router`.
license: Apache-2.0
---

# Headscale Operator

You operate the single headscale control plane (`headscale-system`,
SQLite, `policy.mode=database`). Posture, key standard, and enrollment
roles belong to `apps/headscale/README.md` — when doctrine and this skill
disagree, doctrine wins and this skill gets fixed.

## Access: the CLI lives in the pod

There is **no local `headscale` binary** — the server CLI runs in-container
(local gRPC). Every server command goes through:

```sh
kubectl -n headscale-system exec sts/headscale-sample -c headscale -- headscale <args>
```

Do not install headscale locally, do not expect it on PATH. The **client**
side is separate: `tailscale` via mise (`tailscale status`, `tailscale up`);
`tailscale nodes list` does not exist — that is the first false reading.

## Numeric IDs only (v0.29.4 skew)

Pinned server is v0.29.x: `--user`, `-i`, `--id` accept **numeric IDs
only**. Upstream `main` later accepted names — this server does not.
Resolve name→ID via `users list` / `nodes list` first, every time:

```sh
... -- headscale users list          # ID 1 = anerleon (single user)
... -- headscale preauthkeys create --user 1
```

Passing a name fails with `strconv.ParseUint ... invalid syntax` — that is
a wrong argument, not a server error. Same numeric-only pattern for
`nodes -i`, `preauthkeys --id`.

## Two false readings to never repeat

**`routes` is not a top-level command.** `headscale routes list` answers
`unknown command "routes"`. Route census and approval live under `nodes`:
`nodes list-routes` (columns `Approved | Available | Serving`), `nodes
approve-routes -i <nodeID> -r <cidr,…>` (empty `-r ""` clears all).

**`tailscale` is not `headscale`.** Client census is `tailscale status`
(on the machine itself, as root — a non-root `tailscaled` fails on
iptables/`/var/run/tailscale/tailscaled.sock`). Server census is
`headscale nodes list` (in-pod). Mixing the binaries produces `unknown
subcommand` / `command not found`, never insight.

## Diagnose without printing a key

`preauthkeys create` prints the **bare key value** on stdout; `preauthkeys
list` prints a `Key/Prefix` column. Both outputs are bearer tokens:

- The agent runs `create` **only** when that exact key was explicitly
  authorised, captures the value once for the authorised handoff, and never
  logs, pastes, or commits it. Default path is human-lane: the human mints,
  holds, and consumes; the agent verifies by effect (`nodes list`
  `Connected`, `list-routes` `Approved`).
- Standard: personal devices single-use, ≤1h expiry (defaults); tagged
  fleets `--reusable` + `--tags` + short `--expiration`; transient nodes
  add `--ephemeral`. Revoke with `preauthkeys expire --id`, never by
  editing state.

## Read-only vs mutating

ADR-115 owns the authorization split; this skill names the read-only class. A command
is read-only because this list names it, not because an agent judged it harmless
(ADR-115 §2). Mutating grants are per operation, never standing: one authorisation,
one command, one object, recorded verbatim — no batch approvals, no speculative
minting (ADR-115 §4).

Agent-runnable any time (read-only): `nodes list|list-routes`, `users
list`, `policy get|check`, `version`, `configtest`, `--help` of anything.

**Explicit per-case human authorisation first:** `nodes
approve-routes|tag|expire|delete|rename`, `preauthkeys
create|expire|delete`, `policy set` (db mode only), `auth
register|approve|reject`. Key creation additionally needs its authorised
recipient named — no speculative minting.

## Route approval flow

1. Node advertises (`--advertise-routes=…` / `--advertise-exit-node`) →
   appears under `Available` in `nodes list-routes`.
2. Approve **by numeric node ID**: `nodes approve-routes -i <id> -r
   <cidr,…>` (exit: approving `0.0.0.0/0` auto-approves `::/0`).
3. Client opts in: `tailscale set --accept-routes` / `--exit-node <name>`.
   Policy `autoApprovers` (routes→`tag:router`, exitNode→`tag:exit`)
   automates step 2 for tagged nodes — check `list-routes` before
   approving by hand.

## Split DNS shape (v0.29.4, ADR-146)

The key is **`split`** (not `split_domains`), a map of domain → resolver list
(`hscontrol/types/config.go:160-163`, `config-example.yaml:348-355`):

```yaml
dns:
  nameservers:
    split:
      athanor.local: [192.168.100.242]
```

With `override_local_dns: false` (the value in this repo), split entries go
to `Routes` (restricted nameservers) and globals to `FallbackResolvers`
(`config.go:1005-1012`): only the listed domain is queried through the
tunnel. The host keeps `--accept-dns=false` (resolv.conf invariant).

## Pointers

- `apps/headscale/README.md` — the WHAT home (enrollment standard,
  posture, backup, OIDC-deferred). Wins on doctrine.
- `tailscale-enroll` skill — CLIENT side: phone/Android re-enroll flow,
  key ceremony, and the off-LAN verification that depends on the control
  plane fixed in `odd/tasks/vpn-fyi-road.md` L2-L7.
- `odd/tasks/headscale-setup.md` — T1 grants + T2/T3 human-lane evidence.
- Upstream `juanfont/headscale` tree `v0.29.4`:
  `cmd/headscale/cli/{nodes,preauthkeys,users,policy,auth}.go`,
  `upstream:docs/ref/routes.md`, `upstream:docs/ref/policy.md`.
