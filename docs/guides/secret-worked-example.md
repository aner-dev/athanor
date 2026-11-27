# New-Workload Worked Example (ESO Path)

**Goal:** take a workload that needs a secret from "no record" to "consumer
authenticates", using only the contract path. Normative rules live in
[the payload contract](../conventions/external-secrets-contract.md);
concepts (SSOT, converge, audit, verify-by-effect) in the
[secret-management guide](homelab-secret-management.md) §§3/6–8. This page
shows the order; it invents no new rule.

Placeholder convention: `<ns>` owning namespace, `<app>` workload,
`<prop>` a `snake_case` property, `<resp>` one of the closed responsibility
vocabulary values (`secrets`, `db`, `admin`, `metrics`, `backup`, `config`,
`s3`, `runner`, `cookie`).

## Step 1 — Declare the shape (contract stanza)

Add one payload per target `Secret` to `contracts/contract.yaml`:

```yaml
- namespace: <ns>
  path: k8s/<ns>/<app>
  responsibility: <resp>
  target:
    secretName: <app>-<resp>
    keys:
      <prop>: <CONSUMER_KEY_SPELLING>
  properties:
    - name: <prop>
      generator: external:PROVIDER_TOKEN_NAME   # or random:hex32 / human-ceremony
      rotationClass: external                   # certificate|database|external|generated|none
      rotationOwner: <provider-or-tool>         # mandatory for generated
  consumers:
    - <manifest or workload reading the target Secret>
```

Names: `metadata.name == spec.target.name == target.secretName ==
<app>-<resp>`. Property stays `snake_case`; the target key keeps whatever the
consumer needs (`runner_uuid` → `RUNNER_UUID`). Never put material here.

## Step 2 — Converge (create, never rotate silently)

```bash
mise run bao:converge                                  # additive: missing records/properties only
```

- Supplies `external:` values from the environment; refuses when unset.
- Refuses a property with no `rotationClass`, and a `generated` property
  with no `rotationOwner`.
- A run that declares a pending `adopt:<OLD>` pair aborts until every pair
  is activated with `--adopt-alias OLD=NEW` (guide §9).

## Step 3 — Project (ExternalSecret manifest)

```yaml
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: <app>-<resp>
  namespace: <ns>
spec:
  refreshInterval: 5m
  secretStoreRef:
    name: openbao-store
    kind: ClusterSecretStore
  target:
    name: <app>-<resp>
    creationPolicy: Owner
  dataFrom:
    - extract:
        key: k8s/<ns>/<app>   # mount-relative; never secret/data/...
```

Make it reachable from a `kustomization.yaml`, otherwise the audit reports
it unreachable.

## Step 4 — Audit live (names only, before merging)

```bash
mise run bao:audit            # contract ↔ rendered manifests (CI-safe)
mise run bao:audit --live     # adds contract ↔ live KV (names only)
```

Expect exit `0`. `INFO rotation-none` / `INFO live-extra` are information,
not drift. `ERROR live-missing-record|property` means converge did not land.
A daily in-cluster `CronJob` (`payload-audit`, 06:30) repeats the live half
and posts drift to the `flux-alerts` ntfy topic.

## Step 5 — Verify by effect (the only proof)

```bash
kubectl get externalsecret -n <ns> <app>-<resp> \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}{"\n"}'
# expect: True
```

Then the consumer proves it: the pod authenticates (its log), the handshake
serves the certificate (`openssl s_client ... | openssl x509 -noout
-serial -dates`). Never read the `Secret` `.data` to "confirm" — naming the
Secret is fine, dereferencing it leaks it (guide §6).

## Failure shortcuts

| Symptom | Meaning | Fix |
| :--- | :--- | :--- |
| `Ready=False`, audit `live-missing-property` | converge never wrote `<prop>` | supply the `external:` env var, re-run converge |
| `Ready=False` after adopt declaration | pending `adopt:<OLD>` pair | re-run converge with every `--adopt-alias OLD=NEW` |
| Audit `unknown-manifest` | `ExternalSecret` with no contract payload | add the stanza or the allowlist entry |
| Audit `missing-manifest` | contract payload with no manifest | add the manifest or the allowlist entry |
| Consumer still uses old material | Reloader did not roll it | see the [rotation decision tree](secret-rotation-decision-tree.md) |
