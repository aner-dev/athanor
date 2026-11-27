---
name: secret-contract-proposal
description: >
  Trigger: contracts/contract.yaml needs a new entry, atuin/velero/backup
  keys missing from contract, bao:converge follow-up, ExternalSecret
  references a secret with no contract entry. The contract holds FORMA only
  (paths, names, generators) yet the harness blocks direct agent writes, so
  the path is a brokered apply: /tmp proposal -> contract:apply --dry-run ->
  human approves the diff -> human applies -> converge -> audit. WHAT lives
  in docs/conventions/external-secrets-contract.md (ADR-088).
license: Apache-2.0
---

# Secret Contract Proposal

Scope: homelab repo only. `contracts/contract.yaml` is the SecretPayloadContract
(ADR-088): shape only, never material. The harness denies the `read`/`edit`
tools on it, so the agent never writes, edits, greps or seds that file — the
broker does the write:

```
agent writes a proposal YAML under /tmp
  -> mise run contract:apply -- --proposal /tmp/<x>.yaml --dry-run
  -> human reads the unified diff and approves it
  -> human runs the same command without --dry-run
  -> mise run bao:converge            (material; the operator's risk decision)
  -> bash scripts/validate-secrets-contract.sh && mise run bao:audit
  -> ESO Ready + the consumer reads the projected Secret
```

Accepting the shape is the developer's risk decision, taken when they approve
the diff and when converge runs. No push/PR/merge without an explicit order.

## Procedure

1. **Write the proposal to /tmp** (never into the repo). Fields: `namespace`;
   `path: k8s/<ns>/<app>`; `responsibility`; `target.secretName`
   (`<app>-<responsibility>`) with `target.keys`; `properties[]` carrying
   `name`, `generator`, `rotationClass`, `rotationOwner`; `consumers[]`;
   optional `notes`. Shape only: a `value:`/`data:`/`material:` field is
   refused on arrival. Full file shape: convention §2.
2. **Pick the generator from the closed vocabulary** (never invent one):
   | Generator | Meaning | rotationClass / rotationOwner |
   |---|---|---|
   | `external:<VAR>` | provider-minted outside OpenBao (RustFS, desec, Cloudflare) | `external` / provider name |
   | `random:b64-32`, `random:hex32` | generated at converge | `generated` / `converge` |
   | `preserve` | live value kept as-is, never generated/rotated | `none` / `none` |
   | `human-ceremony` | supplied by the operator, never by the broker | per entry |
   | `adopt:<OLD>` | ADR-095 alias copy, server-side, no value handling | `external` / provider |
   Unsure → `preserve` (non-destructive) and flag the operator to confirm.
   Bucket-scoped RustFS S3 keys mirror the `forgejo-backup` mold
   (`external:<APP>_S3_*`, owner `rustfs`).
3. **Dry-run and hand over the diff.** The broker validates the closed
   vocabulary, the `<app>-<responsibility>` target name, `snake_case`
   properties, target-key coverage, rotation fields and duplicate targets,
   then computes the alphabetical `# --- <app> ---` anchor at runtime and
   prints the unified diff. Show that diff; never try to apply it yourself and
   never hand-edit the file to "finish" the job.
4. **Refusals are answers, not obstacles.** A refusal names the exact flag or
   property and writes nothing. Fix the proposal; do not reach for
   `--strict-material`, which refuses precisely what the ceremony supplies.
5. **Apply (human):** approve diff → run without `--dry-run` → `mise run
   bao:converge` (+ `--adopt-alias OLD=NEW` for `adopt:`) → `mise run
   bao:audit` → verify ESO sync → verify the consumer. The ceremony supplies
   `human-ceremony` values on stdin (`bao kv patch ... key=-`); never paste a
   value into chat.

## References

- Norm: `docs/conventions/external-secrets-contract.md` (ADR-088, §11 agent path)
- Broker: `scripts/contract-apply.sh` — task `cluster:contract-apply`, aliased
  `contract:apply`; gate `bash scripts/validate-secrets-contract.sh`
- Generator aliasing: ADR-095 (`adopt:<OLD>`, server-side copy)
- Rotation lane: `mise run bao:converge` (+ skill `bao-operator` for live
  reads — token rules apply, MATERIAL never printed)

## Authorized lane (`contract:ceremony`)

With explicit per-operation authorization the whole ceremony runs in ONE shell;
the `bao:auth` pop-up IS that authorization, and the lane never authenticates.

```sh
eval "$(mise run bao:auth -- --root)"   # the pop-up authorizes this operation
mise run contract:ceremony -- --proposal /tmp/x.yaml --ceremony-map /tmp/x.map --dry-run
# operator reads the diff, then reruns with the printed digest
mise run contract:ceremony -- --proposal /tmp/x.yaml --ceremony-map /tmp/x.map --approved-diff --proposal-sha256 <digest>
```

- One ordered chain, each step gated on the previous exit 0: apply dry-run →
  apply → ceremony probe + put/patch → `bao:converge` → `validate` → `bao:audit`
  → `--live`.
- Step [c] probes `bao kv metadata get` first. A record that does not exist yet
  is created by `put` of the FIRST staged property and the rest are patched:
  `kv patch` on KVv2 answers 404 before the path exists (first measured on
  `feat/sso-authelia`), so a first-time app cannot be patched onto nothing. An
  existing record stays patch-only. Any other probe failure refuses before a
  single value is written.
- `--approved-diff` + digest is the write gate; a proposal edited after the approved diff is refused.
- The operator stages each `human-ceremony` value in `/tmp`; the map holds
  `KEY:/tmp/path` and the value reaches OpenBao only by stdin redirection
  (`key=- < /tmp/x`). Logs carry path, property and length, never a value;
  `--strict-material` is refused because it contradicts the ceremony it feeds.
- After a successful insert the script stages that one file itself
  (`git add -- <contract>`, logged) and never commits; `--no-stage` opts out.

### First-time onboarding (measured 2026-11-25, ente)

A payload for an app that does not exist yet hits two refusals the molds above
assume away. Both are answers, not obstacles:

- **`preserve` needs something to preserve.** `k8s/<ns>/<app>.db_username` with
  `generator: preserve` fails hard on a missing record
  (`ERROR preserve: ... is missing and must not be generated`). For a first
  onboarding either declare the username `random:hex32` (the value only has to
  match what the consumer reads back from the same Secret) or seed it before
  converge. Seeding is one line and never prints the value:
  `bao kv put secret/k8s/<ns>/<app> db_username=<name>`.
- **Bucket-scoped credentials do not exist until you mint them.** The
  `<APP>_S3_*` mold is `external:`: it reads the pair from the environment at
  converge. Onboard the identity first with `rc admin` (see
  `docs/conventions/rustfs-ops.md`, including the port-forward it needs), export
  `ENTE_S3_ACCESS_KEY`/`..._SECRET_KEY` (and the backup pair) into the converge
  shell, and the pair lands in OpenBao without transiting a transcript.
- **The applier never amends.** `contract-apply.sh` adds payloads and refuses to
  change an existing property (`... is already declared by the contract; this
  applier adds payloads, it never amends them`). One wrong generator at first
  apply is not fixable from the agent side: get the generator right before the
  ceremony, and treat a second proposal for the same property as a signal to stop
  and re-plan.

### One map per proposal

A proposal owns exactly one target Secret, so `--ceremony-map` accepts only
properties declared by THAT proposal. A map naming a second payload is refused
before anything runs:

```
ERROR ceremony-map: <path>.<property> is not on the proposal path <proposal path>
```

Split a multi-Secret onboarding into one proposal, and one map, per target
Secret.

### Resume after a partial run

`[b]` writes the contract; `[c]` can still fail (a missing `/tmp` file, a `bao`
error, a dismissed pop-up). Re-running refuses with `duplicate target …`, so
resume instead: `--resume` re-validates the proposal, proves the live entry is
byte-identical to the anchored insert `[b]` produced (the same diff, expected
empty), skips `[b]` and continues at `[c]`.

```sh
mise run contract:ceremony -- --proposal /tmp/x.yaml --contract contracts/contract.yaml \
  --ceremony-map /tmp/x.map --resume --approved-diff --proposal-sha256 <digest>
```

`--dry-run --resume` proves the entry without running anything live. An entry
that drifted from the anchored insert refuses instead: the lane never adopts
drift silently.

### What the agent still must not do

The staging above lives in reviewed script code (the harness guard inspects agent
commands, not the scripts they run). The agent itself never:

- runs `git add`, `git checkout`, `git restore` or any command naming the
  contract — the lane stages it;
- names a `/tmp` path in an agent-launched `bao` command, `/tmp/*.pem`
  included: a value travels only map → stdin redirection, executed by the lane;
- commits. Staging is enough; the commit follows the normal flow.
