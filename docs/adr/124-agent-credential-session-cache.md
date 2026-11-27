# ADR-124: Agent Credential Session Cache — One Pop-up per 6h Window

- **Status:** Proposed
- **Date:** 2026-11-13
- **Deciders:** Aner
- **Technical Domain:** Security (host credentials), Agent Harness, OpenBao
- **Related ADRs:** ADR-111 (host credential provisioning — D4 reconciled below), ADR-115 (agent exec lanes — §4/§5/§7), ADR-112 (host-plane scoped capability), ADR-118 (`BAO_ADDR` route default), ADR-053 / ADR-055 (record shape)

## Context

`docs/conventions/host-credential-standard.md` settled *where* an agent process
gets a host CLI credential: from OpenBao, into the environment of one process,
after one authorized KeePassXC unlock (the OpenBao root token). It did not
survive contact with the machine, because an export lives exactly as long as the
process that owns it:

- Every agent command is a new process. `eval "$(mise run bao:auth)"` in one
  shell never reaches the next command, so the pop-up returned **per command** —
  the defect the owner reported verbatim ("me esta pidiendo un keepassxc pop-up
  por CADA COMANDO").
- The zero-dialog machine-DB path could not absorb it: the composite key does
  not open `machine.kdbx` (`HMAC mismatch`, measured 2026-11-13), and the
  `secret-tool` fallback authorizes per D-Bus connection
  (`keepassxreboot/keepassxc#7464`), so "Allow always" lasts one process.
  `keepassxc-cli` will never reuse a GUI unlock (upstream #10238).
- The owner's requirement (S1) is a *duration*: one pop-up, once a day, covering
  6 hours of lookups for every consumer.

A short-lived child token of that same unlock is the only mechanism that
transfers the authorization from one process to the next without persisting the
root token.

## Decision Drivers

- One human authorization per day, not per command.
- Least privilege at rest: whatever survives the unlocking process must be
  strictly weaker than the root token.
- No new ceremony: the child derives from an unlock that already happened.
- Doctrine must stay true — a rule that the practice contradicts is worse than
  no rule (ADR-115 §Context).

## Decision

1. **One 6h child token per window, for the whole agent plane.** `bao token
   create -policy=agent-session-reader -ttl=6h`, minted explicitly by
   `mise run bao:session` (alias of `cluster:bao-session`). Not per consumer,
   not per command, not per operation.
2. **Read-only by construction.** `agent-session-reader` (in
   `tofu/openbao/base/policies.tf`) grants `read` on `secret/data/host/agent/*`
   and `list`/`read` on its metadata, nothing else: no `sudo`, no write, no
   `k8s/*` payload path, no `sys/*`.
3. **Cache discipline in one place.** `scripts/bao-session.sh` is the only
   reader of `$XDG_RUNTIME_DIR/bao-session-token` (mode 0600; `TMPDIR` fallback
   at the same mode). It refuses symlinks and any other mode, writes atomically
   (`mktemp` + rename), reuses a child whose remaining TTL exceeds a 30-minute
   floor, and **verifies before writing**: the child must answer its own
   `token lookup -self`, report `agent-session-reader` and a live TTL, or it is
   revoked instead of cached.
4. **Consumers adopt it, or say why they cannot.** The lookup gates (`gh`, `gt`,
   `podman`, `host:mint`/`host:revoke`) take the child when `BAO_TOKEN` is unset.
   Lanes that write to OpenBao (`host:seed`, `contract:ceremony`, converge) do
   not: they detect a live cache and refuse with that exact reason, because a
   read-only child would turn a clear refusal into a 403 mid-write.
5. **`bao:auth` serves the cache, root is explicit.** A live child is printed by
   `bao:auth` with no dialog; `bao:auth -- --root` bypasses the cache for the
   operations that need root, and an unknown flag is a refusal.
6. **Nothing else persists.** No `~/.vault-token`, no shell rc, no argv, no
   second KeePassXC entry. The cache is a runtime path, replaced every 6h and
   gone on reboot or logout.
7. **Minting needs the admin token.** Without `BAO_TOKEN`, `bao:session`
   refuses and names `eval "$(mise run bao:auth)"`; no gate ever mints
   implicitly, so no code path opens a dialog on its own.

## Reconciliation with the records this touches

- **ADR-111 D4 rejects "standing token per consumer, not per-session
  ephemerals".** D4 priced *provider* credentials: 20–100 mints/day, one per
  consumer per session, each costing a D2 acknowledgement. This record mints
  **one** token per 6h window for the whole plane (≤4/day, typically 1), it is
  not a consumer credential at all — it holds read access to the records that
  hold the provider tokens, and no provider token ever enters it. The standing
  per-consumer credentials D4 adopted stay exactly as they are; what changes is
  the transport of the *vault* credential, not the provisioning model, and
  `auth/token/create` is not an ADR-111 mint (no ack, no ceiling, no audit
  line — the bound is the 6h TTL and the read-only policy).
- **ADR-111 D1 (one authorized unlock bounds the operation).** Preserved in
  substance, narrowed in capability: while a child is live, the read gates are
  satisfied without a fresh dialog, but the credential they hold is strictly
  weaker than root and expires in ≤6h. ADR-111's real controls — manifest
  ceiling (D3), audit line (D7), ack-as-decision (D2) — are untouched.
- **ADR-115 §4 (no speculative creation).** The child is created by an explicit
  `mise run bao:session` after an authorized unlock, for a named window,
  never "in case it is needed" inside another operation, and never by a gate.
- **ADR-115 §5 (no `~/.vault-token`, no token in argv).** The cache is not a
  vault-token file: it is session-scoped, 0600, self-expiring, replaced by the
  next mint, and never passed in argv (only read from a file). It is also the
  *least* privileged token in the plane, which is the opposite of the standing
  admin credential §5 forbids.
- **ADR-115 §7 / ADR-112 (host plane).** §7 puts host-side capability outside
  ADR-115 and names ADR-112 as the host plane authority; this is host-plane
  credential transport, so it is scoped under that exit rather than amending
  ADR-115. ADR-112 governs what the host lane may *run*; this bounds what it may
  *hold*. Neither supersedes the other.

## Consequences

- S1 is met mechanically: one pop-up per 6h window, zero while the child lives,
  zero for the materializers themselves.
- A new credential-at-rest surface exists (a 0600 file in `$XDG_RUNTIME_DIR`).
  Mitigations: read-only policy, 6h TTL, runtime-only path, symlink/mode
  refusal, single reader, value never printed or logged.
- `bao:auth` no longer always returns root. A habitual `eval` now yields a
  read-only child; the write ceremonies must ask for `-- --root`. This is a
  deliberate capability *drop*, named in the task hint and in the standard §4.
- Staleness is possible (child revoked server-side). The failure is loud and
  names the policy check; recovery is `mise run bao:session -- mint
  --force`, which still needs the root token.
- Failure modes stay loud and local: missing `bao`/`jq` makes the cache inert
  (today's path runs); a missing policy fails the mint with a message pointing
  at `policies.tf`.
- Re-rationalization hook: if a per-command pop-up is reported again, measure
  `mise run bao:session status` (policy, accessor, remaining TTL, path)
  before changing anything — the cache either exists, is expired, or was never
  minted, and those are different fixes.

## Alternatives considered

- **Persist the root token** (file or rc): rejected — ADR-115 §5, and it widens
  the blast radius from "read host-plane records" to "everything, forever".
- **Desktop-session trust** (GUI unlocked + Secret Service without per-process
  confirmation): no repo change, but it depends on an open DB all day and on an
  upstream feature that is still a draft PR (Aetf/keepassxc#13610). Valid as a
  future *additional* convenience, never as the agent's transport.
- **Per-consumer ephemeral provider tokens:** rejected by ADR-111 D4's own
  arithmetic.
- **Longer than 6h:** rejected — the owner's requirement is 6h, and every extra
  hour is at-rest exposure of a credential that no human is watching.

## Related ADRs

- ADR-111 — host credential provisioning; D4 reconciled explicitly above, D1/D2/D3/D7 untouched.
- ADR-115 — agent exec lanes; §4/§5 respected, §7 is the exit that scopes this record.
- ADR-112 — host-plane scoped capability (the lane authority this borrows from).
- ADR-118 — workstation `BAO_ADDR` default: the child is minted over the same route, no forward.
- ADR-053 / ADR-055 — lifecycle and governance shape of this record.

## References

- `odd/tasks/agent-credential-popups.md` — the plan, its specs (S1–S6) and the measured evidence
  (per-command pop-up, machine-DB HMAC mismatch, upstream keepassxc#7464/#10238/#13610).
- `docs/conventions/host-credential-standard.md` §3 (route), §4 (bounded carry-over),
  §5 (forbidden), §6 (mint wrapper), §7 (pop-up accounting).
- `scripts/bao-session.sh`, `tests/scripts/test-bao-session.sh` — the executable form and its
  offline proof (85 asserts; bao/keepassxc-cli/secret-tool stubs, hermetic PATH).
- `tofu/openbao/base/policies.tf` — `agent-session-reader`.
- `mise/tasks/cluster/bao-session`, `mise/tasks/cluster/bao-auth`.
