# External Secrets Payload Contract

**Status:** Accepted (ADR-088)
**Owner:** Secrets plane (OpenBao + External Secrets Operator)
**Machine-readable source:** `contracts/contract.yaml`
**Verification:** `mise run bao:audit` and `bash scripts/validate-secrets-contract.sh`

## 1. What this standard governs

The contract declares the **shape** of every OpenBao payload that External Secrets
Operator (ESO) projects into Kubernetes:

- the KVv2 path,
- the property names stored in OpenBao,
- how a missing property is generated,
- who rotates it and by what mechanism,
- the target Kubernetes Secret and its keys,
- the manifests that consume it.

It never declares **material**. Values live only in OpenBao. No value, length
probe, diff or log line from this standard may carry secret material.

Three concerns have three homes:

| Concern | Content | Home |
| :--- | :--- | :--- |
| K1 shape | paths, properties, generators, rotation, targets | `contracts/contract.yaml` |
| K2 material | the values | OpenBao only |
| K3 projection | `ExternalSecret` manifests | git, derived from K1 |

## 2. File shape

```yaml
apiVersion: athanor.io/v1alpha1
kind: SecretPayloadContract
metadata:
  name: external-secrets-payload-contract
spec:
  store:
    name: openbao-store
    kind: ClusterSecretStore
    mount: secret
    version: v2
  responsibilityVocabulary: [secrets, db, admin, metrics, backup, config, s3, runner, cookie]
  payloads:
    - namespace: <namespace>
      path: k8s/<namespace>/<app>[/<component>]
      responsibility: <one value from the vocabulary>
      target:
        secretName: <app>-<responsibility>
        keys:
          <property>: <Secret key>
      properties:
        - name: <snake_case property>
          generator: <generator>
          rotationClass: <class>
          rotationOwner: <owner>
      consumers:
        - <manifest or workload that reads the target Secret>
      notes: <optional, one line>
```

One entry exists **per target Secret**. Several entries may share one KV record
when one application has more than one responsibility (Forgejo has `db`, `admin`,
`secrets`, `backup`, `metrics` and `config`).

## 3. Naming

- One `ExternalSecret` per responsibility.
- `metadata.name == spec.target.name == target.secretName`.
- The name is `<app>-<responsibility>`.
- `responsibility` is a closed vocabulary: `secrets`, `db`, `admin`, `metrics`,
  `backup`, `config`, `s3`, `runner`, `cookie`.
- The `ExternalSecret` lives in the namespace of the workload it serves.

`secrets` is the default bundle. The other values exist because the live cluster
already splits them: a Forgejo database credential and a Forgejo admin credential
have different consumers and different blast radii.

### Contract coverage and the allowlist

The contract is the single owner of every payload, so the audit enforces both
halves of that ownership:

- an `ExternalSecret` with no contract payload is `unknown-manifest`;
- a contract payload with no manifest is `missing-manifest`.

Both are **errors**: they make the audit exit non-zero. The only exception is
`contracts/contract-allowlist.yaml`, a bounded and named list of known gaps:

- one entry per id, **no wildcards**, no namespace or name patterns;
- `id` is `<namespace>/<target Secret name>`;
- `kind` is `unknown-manifest` or `missing-manifest`;
- `reason` says why the exception still holds;
- `tracking` says where the reconciliation is tracked.

An allowlisted id stays a `WARN`; an id that is **not** on the list is an
`ERROR`. The allowlist is a debt ledger, not a default: an entry lives only
while the gap is real, and removing the entry is part of closing the gap.
The audit does **not** currently detect an entry whose gap has already closed:
a stale entry stays silent until someone removes it. The audit reads the file
that sits next to the contract (`contracts/contract-allowlist.yaml` for
`contracts/contract.yaml`); `--allowlist FILE` points it elsewhere.

## 4. Path and key form

The canonical `remoteRef.key` and the canonical storage hierarchy are the same
mount-relative string:

```
k8s/<namespace>/<app>[/<component>]
```

- `secret/data/...` and `secret/metadata/...` are **API-level forms**. They appear
  only in OpenTofu policies and in commands.
- Never write `secret/data/` into `remoteRef.key`. ESO strips the mount and the
  `data/` segment, which is why the wrong spelling used to pass silently.
- The store declares `path: secret` and `version: v2`; the manifest key is
  relative to that mount.
- `<namespace>` in the path is the **owning** namespace of the payload, not the
  namespace that consumes the projected Secret. The contract's own
  `namespace:` field names the namespace of the *target* Secret, and the two can
  differ: the RustFS record is owned by `rustfs` and stored at
  `k8s/rustfs/rustfs`, but it is also projected into `openbao`
  (`namespace: openbao`, `path: k8s/rustfs/rustfs`) because the OpenBao
  scheduled-backup CronJob consumes it there.

## 5. Property spelling and target keys

- KV property names are `snake_case`: `api_token`, `db_password`,
  `runner_uuid`. One spelling per property; no aliases.
- `target.keys` maps a property to the Kubernetes Secret key. **The two are
  independent.** The KV property stays `snake_case`; the Secret key keeps
  whatever the consumer needs. The live precedent is `runner_uuid` →
  `RUNNER_UUID`; Forgejo uses `db_username` → `FORGEJO__DATABASE__USER`. The
  audit must not flag a case or spelling difference here.
- A property with no `target.keys` entry is a contract error.

## 6. Generators

| Generator | Meaning |
| :--- | :--- |
| `random:hex32` | 32 random bytes, hex-encoded (64 characters). |
| `random:b64-32` | 32 random bytes, base64-encoded. |
| `external:ENV_NAME` | Read the exact environment variable. Refuse when unset. |
| `human-ceremony` | Cannot be generated by converge; the operator must supply it. |
| `preserve` | Never generated. If the property is missing, converge refuses. |
| `adopt:<OLD>` | Never generated. The property adopts the live value of the legacy property `<OLD>` (§7). |

`external:` names are part of the contract. Reuse the ceremony name that already
exists (`DESEC_API_TOKEN`), otherwise name the variable after the provider and
the payload (`FORGEJO_RUNNER_TOKEN`). Values arrive through `mise [env]
_.file = .env`; the existing `redactions` list (`*_TOKEN`, `*_SECRET`, `*_KEY`)
covers them in task output.

## 7. Property spelling migration (adopt alias)

A spelling migration copies material; it never rotates it. The contract declares
the intent on the new property and the operator activates it once.

- Contract: `generator: adopt:<OLD>` on the new property NEW. OLD is a legacy
  spelling and is **not** a contract property.
- Activation: `mise run bao:converge -- --adopt-alias OLD=NEW`. Repeatable, one
  `OLD=NEW` pair per occurrence.
- Converge copies the **live value of OLD** from the same OpenBao record into
  NEW. No provider call, no generated material, no environment variable, and no
  change to `rotationClass` or `rotationOwner`. It is not a rotation.
- Converge stays additive-only throughout: nothing here deletes, renames or
  silently rotates.

### The legacy property

OLD is never declared (legacy spellings are not `snake_case`, and §5 allows one
spelling per property). It exists in the live record as an extra property.
Converge never writes, deletes or rotates it, and it stays as `live-extra`
information permanently. The adoption is a one-shot migration of a **value**, not
a permanent alias: NEW and OLD never coexist as contract spellings.

### States

| Declaration | Override | Live record | Outcome |
| :--- | :--- | :--- | :--- |
| `adopt:<OLD>` on NEW | absent | NEW absent | converge writes nothing; it fails naming the property and the exact override to run |
| `adopt:<OLD>` on NEW | absent | NEW present | NEW keeps its value; there is nothing to adopt |
| `adopt:<OLD>` on NEW | `OLD=NEW` | NEW absent, OLD live | NEW receives the live value of OLD; OLD is untouched |
| `adopt:<OLD>` on NEW | `OLD=NEW` | NEW absent, OLD absent | converge fails: nothing to adopt, zero writes |
| `adopt:<OLD>` on NEW | `OLD=NEW` | NEW present | NEW keeps its value: no copy, no rotation, no write for that property |

A declared migration is never silently skipped.

### Validation

The override is validated against the contract before anything is written: each
`OLD=NEW` pair must match exactly one declared `adopt:<OLD>` property. A pair
matching none or more than one declaration is an error, and so is a duplicated
source.

### Rotation

`--rotate` on a property that declares `adopt:<OLD>` is an error: the source is a
frozen legacy value, so there is nothing to rotate from. The real rotation path
is the provider's, followed by restoring the property's real generator
(`external:ENV_NAME` or `random:*`) in the contract and converging with the
provider's value.

### Lifecycle

1. The contract declares `adopt:<OLD>` on NEW. This state is auditable in git and
   holds no material.
2. The operator runs converge with `--adopt-alias OLD=NEW`.
3. NEW holds the legacy material; OLD stays live as information, permanently.
4. When the provider is rotated for real, the contract's generator for NEW goes
   back to its real one and the explicit rotation path (§9) applies. Step 4 is a
   later change, after the ceremony.

### Audit

A completed adoption is `INFO adopt-alias: OLD→NEW`; a declared but not yet
activated one is a warning, not drift. An adoption is never an error while the
legacy property is live.

## 8. Rotation fields

Every property declares both fields:

| `rotationClass` | Owner | Meaning |
| :--- | :--- | :--- |
| `certificate` | `cert-manager` | renewed in place; Reloader rolls the consumer |
| `database` | `cloudnative-pg` | `DatabaseRole` update; ESO reads the result |
| `external` | provider / operator | provider API, then `converge --rotate-external --rotate` (§9) |
| `generated` | `converge` | internal random value; `rotationOwner` mandatory |
| `none` | nobody | static; reported by the audit, never rotated silently |

The audit reports every `none` property and fails a `generated` property whose
`rotationOwner` is empty. That failure is the explicit trigger for the future
write path (ADR-088 §4). No write identity is granted by this convention.

## 9. Converge

`mise run bao:converge` is additive:

- creates a missing record;
- adds missing properties by read-modify-write of the full record;
- preserves every existing property;
- refuses `external:` generators with an unset environment variable;
- refuses a property whose entry has no `rotationClass`;
- never rotates silently.

Rotation is explicit:

```
mise run bao:converge -- --rotate k8s/<ns>/<app>.<property>
```

The operator rotates at the provider first, then runs the command; consumers read
the new value on the next ESO refresh. Logs contain path, property and length
only.

For a `rotationClass: external` property the order above is **enforced**, not
advised. Converge can only write what the operator's environment carries, so a
blind rotation replaces a credential the provider issued with one it never saw:
measured 2026-10-21, that invalidated the Forgejo runner registration and the
working pair had to be restored with `bao kv rollback`. The command therefore
refuses that class unless the acknowledgement is explicit:

```
mise run bao:converge -- --rotate-external --rotate k8s/<ns>/<app>.<property>
```

The flag is an acknowledgement, not an override: converge cannot check with the
provider whether a value is legitimate, so it only forces the two steps to be
deliberate. A refusal happens while arguments are parsed — the live record is
neither read nor written.

## 10. Audit

`mise run bao:audit` is read-only. It compares:

1. contract ↔ rendered manifests: naming vocabulary, `metadata.name ==
   target.name`, canonical key form, `snake_case` properties, store existence,
   target-key coverage, manifest reachability from a `kustomization.yaml`;
2. contract ↔ live KV (with `--live`): record and declared property existence;
3. rotation coverage: every `none` property is reported.

It never reads a value into output. CI runs the rendered-manifest half; the
scheduled in-cluster job runs the live half.

### Labels and exit codes

| Label | Meaning |
| :--- | :--- |
| `ERROR unknown-manifest` | an `ExternalSecret` has no contract payload and is not allowlisted |
| `ERROR missing-manifest` | a contract payload has no manifest and is not allowlisted |
| `ERROR live-missing-record` | a declared KV record does not exist live |
| `ERROR live-missing-property` | a declared property is absent from the live record |
| `WARN unknown-manifest` | an `ExternalSecret` has no contract payload; the id is allowlisted |
| `WARN missing-manifest` | a contract payload has no manifest; the id is allowlisted |
| `INFO rotation-none` | a property nobody rotates |
| `INFO live-extra` | the live record carries a property the contract does not declare |
| `ERROR live-unavailable` | OpenBao could not be reached or `bao` is missing; an operational failure, never drift |
| `ERROR contract-schema` | the contract is missing, unparseable or malformed |
| `ERROR allowlist-schema` | the allowlist is missing, unparseable or malformed |
| `INFO adopt-alias` | `INFO adopt-alias: OLD→NEW`: the migration ran and both properties are live |
| `WARN adopt-alias` | `WARN adopt-alias: declared but not activated`: the override has not run (§7) |

An `adopt:<OLD>` pair is never an `ERROR` while the legacy property is live; the
in-cluster audit emits the same labels and never treats an adoption as drift.

The table covers the contract-coverage labels. `bao-audit` also emits naming,
key-form, path-match, property-case, property-declared, target-name,
target-keys, store-exists, rotation-owner, reachability and manifest-unreadable
errors; `grep -oE '(error|warn|info) [a-z-]+' mise/tasks/cluster/bao-audit` is
the authoritative list.

Exit codes: `0` clean, `1` drift or an unreadable/invalid contract, allowlist
or manifest (`contract-schema`, `allowlist-schema`, `manifest-unreadable`),
`2` usage error (a malformed argument).

The run exits non-zero on: missing record, missing property, misspelled
property, unreachable manifest, non-existent store, non-canonical key form,
out-of-vocabulary target name, `generated` without `rotationOwner`, an
`ExternalSecret` without a contract payload (`unknown-manifest`), and a contract
payload without a manifest (`missing-manifest`).

### What the audit does not prove

The audit compares the contract against the manifests and against the live KV
record. It does **not** resolve a consumer's `secretKeyRef` against the target
Secret's keys: **consumer-side key coverage is out of scope**. A workload can
reference a key that the projected Secret does not carry and the audit stays
silent, because the consumer side is not part of the contract's own shape.

## 11. Adding a payload

1. Add the contract entry (path, properties, generator, rotation, target, keys).
2. Run `mise run bao:converge`; supply any `external:` values.
3. Add the `ExternalSecret` with the contract's target name and mount-relative
   key; make it reachable from a `kustomization.yaml`.
4. Run `mise run bao:audit --live` and confirm the entry passes before merging.

### Agent path (brokered)

An agent never writes this file: it writes a shape-only proposal under `/tmp`.

- `mise run contract:apply -- --proposal /tmp/<x>.yaml --dry-run` validates the
  vocabulary, naming, `snake_case`, target keys, rotation and duplicate targets,
  then prints the diff against the alphabetical `# --- <app> ---` anchor computed
  at runtime; a refusal names the flag or property and writes nothing.
- The operator approves the diff and reruns without `--dry-run` (FORMA only;
  accepting it and `mise run bao:converge` is their risk decision).
- `generator: human-ceremony` is declared by the agent, the value supplied by the
  operator on stdin (`bao kv patch ... key=-`); verification stays
  `scripts/validate-secrets-contract.sh`, `mise run bao:audit`, ESO `Ready`.

### Authorized lane (agent runs the chain)

Under explicit per-operation authorization (the `bao:auth` pop-up), an agent runs
the whole chain in one shell: `mise run contract:ceremony -- --proposal <f>
[--ceremony-map <f>] --dry-run`, then the same command with `--approved-diff
--proposal-sha256 <digest printed by the dry-run>`. The human still owns the diff
approval and stages each `human-ceremony` value in a `/tmp` file the map points
at; the value reaches OpenBao only by stdin redirection. Without that
authorization nothing live runs.

- **Ceremony step [c] creates a record before patching it.** It probes
  `bao kv metadata get` first: 404 means the record does not exist yet, so the
  first staged property is written with `kv put` and the rest with `kv patch`
  (`kv patch` on KVv2 returns 404 until the path exists — measured on the first
  real payload). An existing record stays patch-only; any other probe failure
  refuses before a value is written.
- **One `--ceremony-map` per proposal.** A proposal owns one target Secret, so a
  map entry on a different path is refused with `ERROR ceremony-map:
  <path>.<property> is not on the proposal path <proposal path>`.
- **`--resume` after a partial run.** When `[b]` wrote the contract and `[c]`
  failed, re-running refuses with `duplicate target …`. `--resume` re-validates
  the proposal, proves the live entry is byte-identical to the anchored insert
  `[b]` produced (the same diff, expected empty), skips `[b]` and continues at
  `[c]`; a diverged entry refuses rather than adopting the drift.
- **The script stages, the agent does not.** After a successful insert the lane
  runs `git add -- <contract>` on that one file and logs it (`--no-stage` opts
  out); it never commits. The agent never runs `git add`/`git checkout` on the
  contract and never names a `/tmp` path, `/tmp/*.pem` included, in an agent
  command.

## 12. Limits

- Single-node homelab; the store is `ClusterSecretStore` and the ESO policy can
  read all `k8s/*`.
- Provider-side rotation remains a human ceremony.
- The write path is design-only until the audit triggers it.
- The audit proves shape, not correctness of a value.
- A `preserve` property cannot be converged onto a fresh record: converge
  refuses to invent it. Disaster recovery for a record that holds `preserve`
  properties is a restore from backup, not a converge run.
- Consumer-side key coverage is not proven either: the audit never resolves a
  consumer's `secretKeyRef` against the target Secret's keys (§10).
