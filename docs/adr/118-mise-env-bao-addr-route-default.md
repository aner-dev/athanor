# ADR-118: Workstation `BAO_ADDR` Default Is the Declarative Route

- **Status:** Accepted
- **Date:** 2026-11-12
- **Deciders:** Aner (operator-authorized; implemented same day)
- **Technical Domain:** Security / Secrets / PKI — workstation client config

## Context

Agent flows asked the human to run
`kubectl port-forward -n openbao svc/openbao-openbao 8200:8200` 15+ times a
day even though `HTTPRoute bao.athanor.local` already exists on
`internal-gateway:websecure` (feature `odd/tasks/openbao-agent-access.md`,
S1–S4). T3–T6 redirected every agent-facing message to
`export BAO_ADDR=https://bao.athanor.local` — and T6 proved by effect that
the export **never reaches `mise run` tasks**: `mise.toml [env]` pins
`BAO_ADDR` to loopback even when exported
(`export BAO_ADDR=https://probe.invalid` + `mise env` → still loopback;
`mise run gt:agent` died on loopback with the route exported and no forward
up). So the whole `gh:agent / gt:agent / bao:verify / podman-login-forgejo`
lane stayed loopback-pinned: S3 ("el flujo no debe pararse por este forward")
was only half-met — true for direct `bao`, false for every `mise run` path.

## Decision

The workstation client default moves to the route:

```toml
BAO_ADDR = "https://bao.athanor.local"
```

in `mise.toml [env]`. Scope is precise: this covers everything mise-mediated
(`mise run` tasks, `mise env`/`mise x`, shells with mise activation) — no
export needed, no forward needed there. Bare `bao` outside mise keeps its own
compiled loopback default and still needs the one-line export (the skills keep
that line; only `mise run` guidance drops it). Deliberately untouched: `VAULT_ADDR` (stays loopback as
`vault`-CLI fallback/compat), `TF_VAR_openbao_addr` (OpenTofu provider pin —
provisioning lane, not workstation client), `TF_VAR_transit_openbao_addr`
(`:8201` has no route; transit stays loopback).

## Consequences

- Agents stop asking for the forward on every `mise run` vault read; the
  forward returns to break-glass-only, matching all T3–T6 messaging.
- `mise run` still applies `[env]` over exports (mechanism unchanged) — it now
  just applies the *right* value. An export can no longer steer `mise run`
  tasks; that was never reliable (T6) and is now unnecessary.
- Break-glass when the route itself is down: forward up **plus** call the
  underlying script directly with `BAO_ADDR=http://127.0.0.1:8200` (direct
  scripts honor the environment; only `mise run` applies `[env]`). Proven in
  the T7 E2E. This escape is documented in the four task headers.
- Failure-mode flip, accepted explicitly: before, off-route operation failed
  closed (forward required); now, a route outage breaks all workstation vault
  reads until the forward + direct-script escape is used. Workstation flows
  run on LAN (Blocky `.242` → `.241`, internal wildcard TLS); off-LAN
  operation was never supported by this default either (loopback needs an
  SSH-tunneled forward, unchanged).
- CI unaffected: the `ATHANOR_CI_GATE=1` sentinel path never touches
  workstation key material, and no CI job consumes `BAO_ADDR`.
- Re-rationalization hook: if the route ever becomes less reliable than a
  forward (e.g. Gateway outages longer than the documented ~60 s Cilium
  settling window), revert this one line and re-adopt the T6 caveat texts
  (kept in git history: commits `942358ce` boundary paragraphs).

## Considered Options

- Keep loopback default + docs-only (T6 caveat): rejected — leaves S3 unmet
  for all `mise run` paths (proven RED), keeps the 15x/day forward alive
  exactly where agents hit it most.
- Per-task env override instead of changing the default: rejected — mise
  offers no per-task override of `[env]` keys (only `--allow-env/--deny-env`
  sandbox flags); scattering workarounds across four tasks is strictly worse
  than one default.
- Change the default without ADR: rejected — S8 of the feature doc and the
  `bao-operator` skill both require an ADR for `[env]` metadata; this record
  is that ADR.

## Related ADRs

- ADR-111 (host credential provisioning under one unlock; Proposed) — the
  flows this default unblocks.
- ADR-088 (secret payload contract; Accepted) — payload shape, untouched.
- ADR-053 (lifecycle; Accepted) — this record follows §2 (INDEX row +
  in-file links).
