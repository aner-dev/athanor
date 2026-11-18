---
name: bao-operator
description: >
  Trigger: bao, openbao, openbao kv, rotate, rollback, root token, external
  secret. OpenBao operator for the athanor homelab — authenticate without leaking
  a token, read and rotate KV v2 records through the OpenBao-ESO contract, audit
  the live mount, and roll back a bad rotation. Use when a task touches
  `secret/k8s/<ns>/<app>`, `mise run bao:*`, a 403 on
  `sys/internal/ui/mounts`, or an ExternalSecret that will not sync.
license: Apache-2.0
---

# OpenBao Operator

You operate the single OpenBao instance behind the External Secrets Operator. Payload
shape, property spellings, and rotation fields belong to
`docs/conventions/external-secrets-contract.md` (ADR-088) — when doctrine and this
skill disagree, doctrine wins and this skill gets fixed.

## Access and identity

`bao secrets list` shows the KV v2 mount is `secret/`, so every record path is
`secret/k8s/<ns>/<app>`. A path that drops the mount is not a record.

- **Human, per session:** `eval "$(mise run cluster:bao-auth)"`. The token comes
  from KeePassXC via `secret-tool` and dies with that shell.
- **Agent:** prefer the session child — `eval "$(mise run bao:auth)"` serves the cached 6h child with zero prompt when live (`mise run bao:session status`), minted explicitly with `mise run bao:session` (one pop-up per 6h window). Operations that write (`host:seed`, `contract:ceremony`, converge, `tofu apply`, `bao policy write`) need root: `eval "$(mise run bao:auth -- --root)"` in that shell. Never `secret-tool lookup Title ...` in an agent shell (human-only per sysadmin doctrine); never `~/.vault-token`; never keep an export across calls (fresh process per call). Attempt order inside `bao-auth`: live session cache → keyfile-only machine DB (`keepassxc-cli show -s --no-password --key-file`, no D-Bus, no per-call dialog) → `secret-tool` fallback, loud on stderr. Full command reference (hands-on verified, ADR-015): sysadmin `upstream:skills/keepassxc-cli/SKILL.md`.
- **`~/.vault-token` must NOT exist.** It makes a non-expiring root token ambient
  to every process of that user — an always-on credential with no authorisation
  step.

## Session child vs root (6h cache)

| Operation | Credential | Why |
|---|---|---|
| `gh`/`gt`/`podman` lookups, `bao audit --live`, reads | session child (default) | read-only, least privilege, zero pop-up while live |
| `host:mint`, `host:revoke` | session child | reads the admin PAT from the vault; Forgejo calls use the PAT's scopes, not root |
| `host:seed`, `contract:ceremony`, `converge --rotate*`, `tofu apply`, `bao policy write` | root (`-- --root`) | they write: a read-only child turns a clear refusal into a mid-write 403 |

Mint explicitly (`mise run bao:session`, one pop-up per 6h window); verify with
`mise run bao:session status` (policy, accessor, remaining TTL — shapes only).
The cache file (`$XDG_RUNTIME_DIR/bao-session-token`, 0600) is runtime state,
never committed, never copied. If a rotation or incident invalidates the child,
the next command re-mints with one pop-up — that is the designed recovery, not
a failure.

## Connectivity: the route first, the forward as break-glass

Reaching this instance is a **declarative route**, not a manual port-forward — and the
first move for any agent is the route:

```sh
export BAO_ADDR=https://bao.athanor.local    # route first: no port-forward, no -k
bao status                                    # Sealed false is the health read
```

- The route exists in git: `HTTPRoute openbao`
  (`infrastructure/controllers/core/security/openbao/base/networking/route-http.yaml:1-30`),
  hostname `bao.athanor.local`, parent `internal-gateway`/`kube-system`/`websecure`,
  backend `openbao-openbao:8200`. DNS is the `*.athanor.local` wildcard
  (`docs/conventions/dns-subdomains.md:19-20`) resolving to `192.168.100.241` via
  Blocky at `.242`; TLS is the internal wildcard, so `-k` is never needed.
- Verified by effect 2026-11-12 (no forward running): `GET /v1/sys/health` → `200`
  without `-k`, `sealed:false`, and `BAO_ADDR=https://bao.athanor.local bao status`
  → `Sealed false`. A first-request Envoy `503` followed by `200` is a recorded
  flap — retry once before calling it an outage.
- The repo default `BAO_ADDR=http://127.0.0.1:8200` (`mise.toml [env]`) only answers
  while a **manual** forward is up
  (`kubectl port-forward -n openbao svc/openbao-openbao 8200:8200`). That forward is
  **break-glass only**: use it when the route itself is down, and never as the first
  thing you ask a human to run. This skill is messaging, not policy: changing the
  `[env]` default is metadata work and needs its own ADR.
- A permanent forward unit is not the fix. Escalation rule, the trade-offs, and the
  evidence: `docs/til/2026-11-12-port-forward-vs-declarative-route.md`.
- Route is the default for everything mise-mediated (`mise.toml [env]`, ADR-118):
  `mise run` needs no export, no forward. Bare `bao` outside mise keeps its
  compiled loopback default — keep the one-line export from the block above.
  Break-glass (route down) is forward up + direct script with
  `BAO_ADDR=http://127.0.0.1:8200` — `mise run` applies `[env]` over exports,
  so only direct scripts honor the override (verified 2026-11-12).

## Host-plane records (outside the contract)

`secret/host/agent/*` holds machine credentials (`gh`, `gt`, `desec`, registry)
and is NOT in `contracts/contract.yaml`: no `converge`, no audit coverage for
its values, no ESO projection. It is the only surface a 6h session child can
read — plan exposure accordingly (a leaked child reads exactly this subtree).

Patch values only via stdin, never argv/chat/env-files:

```sh
bao kv patch secret/host/agent/<rec> <prop>=- < /tmp/new-value && shred -u /tmp/new-value
```

Orient by names/versions only: `bao kv list secret/host/agent`,
`bao kv metadata get secret/host/agent/<rec>`, digests via
`bao kv get -field=<prop> ... | sha256sum` (never print the field).
A value rotated at the provider first (external class) is patched the same way;
`converge --rotate*` does not apply here — it only writes contract payloads.

## Two false readings to never repeat

**A `403` is usually a wrong path — or a preflight that cannot resolve sub-paths.** A `bao` call on a path without its mount
prefix answers `403` on the preflight `sys/internal/ui/mounts/<path>`. That is a
wrong path, not a permissions problem: `k8s/...` is wrong, `secret/k8s/...` is
right. Proven live 2026-10-26 (hashicorp/vault#11434 semantics, generic 403 by
design): on this server even the mount-correct sub-path form 403s on the preflight —
with a valid root token — while the mount root resolves. So every `bao kv`
command uses the mount-flag form (`-mount=secret k8s/<ns>/<app>`), which resolves
via `sys/mounts` instead of the preflight.

**A digest of nothing is not a measurement.** `sha256sum` of a failed or empty
read is `e3b0c44298fc1c14` — the digest of the empty string. It looks like a
value comparison and proves nothing. Establish identity with `bao token lookup`
and the mount with `bao secrets list` first, then read.

## Diagnose without printing a value

Compare digests, never plaintexts — the record field, then the same field as the
consumer pod sees it:

```sh
bao kv get -field=<prop> -mount=secret k8s/<ns>/<app> | tr -d '\n' | sha256sum | cut -c1-16
kubectl -n <ns> exec deploy/<app> -- sh -c 'tr -d "\n" < /secrets/<KEY>' | sha256sum | cut -c1-16
```

Equal prefixes mean the consumer holds the current value; a mismatch means the sync
never landed. `bao kv metadata get` lists versions and timestamps only — orient with
it, never treat it as proof of content.

## Policy writes (additive, idempotent)

Render the HCL from `tofu/openbao/base/policies.tf` (FORMA only: paths +
capabilities, never values), write it, verify the write:

```sh
bao policy write <name> <rendered.hcl>   # PUT = upsert, no state needed
bao policy read <name>                    # prints rules = shape, safe to show
```

Vault `PUT` is idempotent: a CLI-written policy and a later `tofu apply` of
the same HCL converge without state debt. Never `tofu apply` a full module
from a stateless checkout: with empty state every resource reads as "to add"
(measured 2026-11-13: 28 to-add including mounts and PKI). The policy is live
the moment the write succeeds — no merge, no reconcile, no waiting.

## Audit

`mise run bao:audit --live` — live mode only inspects OpenBao. Semantics:
`docs/conventions/external-secrets-contract.md` §10.

## Rotate, in the only correct order

> Kinds and field semantics: `docs/guides/secret-rotation-decision-tree.md`;
> `docs/conventions/external-secrets-contract.md` §8. `converge` stays
> additive below — the flag is what authorizes the write.

For a `rotationClass: external` property, rotate at the provider, export the fresh value into the environment,
then `mise run bao:converge --rotate-external --rotate <path>.<property>`.

Without `--rotate-external` converge refuses, because it can only write what the
environment carries, and a locally supplied value invalidates a credential the
provider issued (measured 2026-10-21 on the Forgejo runner registration). The
refusal happens during argument parsing: nothing is read or written.

Undo a bad rotation with the KV history: `bao kv metadata get -mount=secret <record>` to find
the last good version, `bao kv rollback -mount=secret -version=<N> <record>` (`<record>`
is mount-relative, e.g. `k8s/<ns>/<app>`), then force the
consumer:
`kubectl -n forgejo-runner annotate externalsecret forgejo-runner force-sync=$(date +%s) --overwrite`
and restart the consumer, verifying by effect (the runner logs
`declared successfully`).

## Adding a payload (§11, in this exact order)

1. Add the contract entry (path, properties, generator, rotation, target, keys).
2. Run `mise run bao:converge`; supply any `external:` values.
3. Add the `ExternalSecret` with the contract's target name and mount-relative key; make it reachable from a `kustomization.yaml`.
4. Run `mise run bao:audit --live` and confirm the entry passes before merging.

The audit does **not** prove consumer-side key coverage — confirm it yourself
before merging. Details: contract §10/§12; end-to-end: `docs/guides/secret-worked-example.md`.

## Root replacement without quorum (verified 2026-11-12)

`generate-root` and `rotate-keys` verify the same quorum: with a mixed or lost
share set, both stay blocked and neither can bootstrap the other. If a valid
root still exists, it can mint its own replacement — no shares needed
(verified: `bao token create -policy=root -orphan` yields `duration ∞`,
non-renewable, the exact shape of an init-minted root):

1. Mint to a 0600 file, never to chat, argv, or a terminal render:
   `bao token create -policy=root -orphan -display-name="<reason>" > <file>`.
   Prove shape without printing: byte count (26) and `s.` prefix only.
2. The human stores the value in KeePassXC (main entry + machine DB via
   `keepassxc-cli edit ... -p`, blind prompt). Never copy shares or tokens
   line-by-line out of rendered terminal text — extract byte-exact with
   `secret-tool lookup <title> | sed -n '<N>p' | awk '{print $NF}'` and pipe in.
3. Verify BEFORE shredding, all without printing values: digest-compare
   file-vs-entry, then the normal path
   (`eval "$(mise run bao:auth)"` + `bao token lookup -field=accessor` —
   never bare `lookup`, it prints the token in `id`), new accessor, no pop-up.
4. Revoke the old root by accessor only, shred the file, clear scrollback.

A first-submit `1/3` proves nothing alone; only `3/3` validates. Repeated
third-share failures against one verified pair mean a mixed set, not copy
error. A failed submit resets displayed progress — `cancel` and fresh `-init`
(fresh nonce + OTP) rather than continuing a tainted attempt.

## generate-root ceremony (authenticated endpoint, v2.6+)

- `-init` prints nonce + OTP only; it never outputs keys. The OTP decodes at
  the end; a cancelled or superseded attempt burns its OTP.
- Progress consumes one recovery key per call. Prefer the TTY prompt over
  argv (history survives argv, not keystrokes), or `-` to read the key from
  stdin for byte-exact piping.
- `-status` inspects; `-cancel` resets. A mismatch error names no values —
  report progress numbers only.

## Quorum triage (mixed or lost share set)

- A first-submit `1/3` proves nothing alone (a single share cannot verify
  against nothing); only `3/3` validates. A failed submit resets displayed
  progress — `cancel` and fresh `-init` (fresh nonce + OTP) rather than
  continuing a tainted attempt.
- Three third-share failures against one verified pair (all byte-exact, no
  clipboard involved) mean a mixed set, not copy error. Then: complete the
  ceremony with any verifying triple if one exists, else declare quorum lost
  and switch to root-mints-root above.
- Never copy shares line-by-line out of rendered terminal text; extract with
  `secret-tool lookup <title> | sed -n '<N>p' | awk '{print $NF}'` and pipe in.

## Stale machine DB diagnosis (no values)

Shape check passes (single value, no dump markers) but live lookup 403s →
the stored value is not a currently valid token → reprovision the entry,
don't debug the network. `mise run bao:verify` automates exactly this
(shape gate + live gate, exit 0/1, accessor only).

## Pointers

- `docs/guides/secret-management.md` — the WHAT home (which standard a new
  workload follows, unskippable agent/GitHub/exposure constraints). When this
  skill and the guide disagree on WHAT, the guide wins for doctrine and this
  skill gets fixed; this skill keeps the operator HOW.
- `docs/conventions/external-secrets-contract.md` — §6 generators, §8 rotation
  fields, §9 converge, §10 audit, §11 adding a payload, §12 limits.
- `mise/tasks/cluster/bao-converge`, `bao-audit`, `bao-auth` — the runners above.
- T2 pieces (WHAT homes; this skill keeps only the commands):
  - `docs/guides/sops-implementation-manual.md` — SOPS setup/rotation (S2a).
  - `docs/guides/secret-worked-example.md` — end-to-end new-workload example (S2b).
  - `docs/conventions/publish-redaction-rules.md` — publish/redaction boundary (S2c).
  - `docs/guides/secret-rotation-decision-tree.md` — routine vs exposure vs
    key-compromise + Reloader semantics (S2d).
  - `docs/guides/human-vs-agentic-responsibility-matrix.md` — who mints/holds/rotates
    per class (S2e).

> Note (T3, refreshed at close): the central guide (T1) and the 5 T2 pieces
> have landed (T1/T2 work-unit commits); the paths above are live WHAT homes.
> The contract remains the normative payload source; the guide routes to it.
> No operator command above changed in T3.
