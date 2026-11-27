# T5 — secret contract proposal + gap analysis (Prowlarr)

Status: **proposal only — nothing in `secrets/contract.yaml` was written by the
agent.** Home of the rule: `docs/conventions/external-secrets-contract.md`
(ADR-088). Ceremony owner: the human.

## What the app does

Prowlarr mints its own API key on first boot:

```
ApiKey => _authOptions.ApiKey ?? GetValue("ApiKey", GenerateApiKey())
```

The value lands in `/config/config.xml` inside the `prowlarr-config` PVC. It is
therefore a **credential the app mints for itself** — not a value we can generate
and hand down, unless env seeding is proven (it is not: the options-binding env
spelling is unverified, and a wrong guess silently desyncs the app's live key
from OpenBao, which is worse than not trying).

## Decision: `preserve` + one documented adoption ceremony

Contract entry to apply (single target Secret, `secrets` responsibility):

```yaml
  - namespace: media
    path: k8s/media/prowlarr
    responsibility: secrets
    target:
      secretName: prowlarr-secrets
      keys:
        api_key: api_key
    properties:
      - name: api_key
        generator: preserve
        rotationClass: external
        rotationOwner: prowlarr (app-minted on first boot)
    consumers:
      - radarr   # reads it when *arr wiring lands; no in-cluster consumer today
      - sonarr   # same
    notes: >-
      Prowlarr generates this key itself; it is adopted once from
      /config/config.xml, never generated. Rotating it means changing it in the
      Prowlarr UI and re-adopting.
```

Then, in order:

1. `mise run bao:converge` — creates the record; `preserve` properties are
   refused while missing, so this run reports the missing property, not a value.
2. Human adoption ceremony (one authorized OpenBao unlock, value never in argv):

   ```sh
   # read the key in the Prowlarr UI (Settings > General), then:
   read -s "KEY?prowlarr api key: "
   printf '%s' "$KEY" | bao kv patch -mount=secret k8s/media/prowlarr api_key=-
   ```

   `kv patch`, never `kv put` — `put` replaces the whole record
   (`docs/til/2026-11-05-overwrite-is-rotation.md`).
3. `mise run bao:audit --live` — proves contract ↔ live record ↔ manifest.
4. Only then does `apps/media/base/security/external-secret.yaml`
   (`prowlarr-secrets`, `refreshInterval: 1h`, `ClusterSecretStore openbao-store`,
   per-key `data[]`, qbittorrent mold) land in the same commit as the contract
   entry's effect. A manifest before the payload is an `unknown-manifest` audit
   ERROR, so the order is not cosmetic.

## Gaps found in the secrets system (report, not a redesign)

1. **No ingress for a value that lives in a workload.** `random:*` generates,
   `adopt:<OLD>` only reads the *same* OpenBao record, `preserve` and
   `human-ceremony` refuse to create. `external:ENV` is the only out-of-band
   door and it is env-only, with no task that puts an app's value there.
   *Minimal extension:* let `scripts/host-seed.sh` write `k8s/*` behind an
   explicit `--allow-cluster-payload` flag (it already has stdin-not-argv, a CAS
   create/rotate guard and no-value-in-log).
2. **The `preserve` supply ceremony is undocumented.** §12 only says "DR =
   restore from backup", which is circular for a value the app minted. The
   precedent is a session log (qBittorrent's `bao kv put`), not a documented
   procedure. *Minimal extension:* one §6/§7 subsection with the two commands
   above and who runs them.
3. **The audit forces an `ExternalSecret` that nothing consumes.** A `secrets`
   payload projected only for future cross-app use still needs its manifest.
   That works here (`radarr`/`sonarr` will read it), but the contract has no way
   to express "no in-cluster consumer yet" other than the consumers list.
4. **Asymmetric write planes.** The host plane has a guarded writer
   (`host-seed.sh`, ADR-111); the cluster plane has none — converge only
   generates or copies. Any hand write to `k8s/*` bypasses the CAS and
   rotation-class refusals.
5. **No rule about backing up a PVC that holds credentials.** Neither
   `docs/guides/storage-management.md` nor the contract forbids or permits it;
   the lane is keyed on data class, never on secret content. This slice decided
   *include* `/config` in the weekly S3 lane (recoverability) and accepted that
   indexer credentials travel to `athanor-backups` until indexers become
   contract-driven config. If that trade-off generalises to more apps, it wants
   a written rule, not a per-slice footnote.

## Second-order item (not this slice)

Indexer API keys typed in the Prowlarr UI live in its sqlite. The durable fix is
not "encrypt the backup" but moving indexers to config-as-code (Recyclarr /
Guide-Sync class), which the arr-stack standards already flag as the future
direction (`docs/guides/arr-stack-standards.md` L3a). Out of scope here (S6).

---

## Approved ceremony (operator 2026-11-10) — exact sequence and conditions

Approved as proposed (`preserve` + human ceremony), with three conditions.

**Sequence** (each step is observable; stop at the first non-zero):

1. **Deploy without the secret.** The workload references nothing from
   `prowlarr-secrets`: `/config` starts empty, Prowlarr mints its own key, the
   pod is Ready on `/ping`. Nothing may hard-require the projected Secret — so
   if a later slice adds `env`/`envFrom` from that Secret, it must be optional,
   and that constraint belongs beside the reference, not only here.
2. **Extract over the tailnet** — the human reads the key in the Prowlarr UI
   (Settings → General) via port-forward; the agent never reads
   `/config/config.xml` or the Secret (material).
3. **`bao kv patch -mount=secret k8s/media/prowlarr api_key=-`** from stdin —
   human-executed, one explicit per-operation root-token authorization, value
   never in argv, `patch` never `put`.
4. **`mise run bao:converge`** — no longer refuses the `preserve` property; it
   keeps the value it finds.
5. **`mise run bao:audit --live`** — contract ↔ record ↔ manifest agree.
6. **`ExternalSecret` in the same commit** as the contract's effect (a manifest
   before the payload is an `unknown-manifest` audit ERROR).
7. **Restart** (`kubectl -n media rollout restart deploy/prowlarr`) and **verify
   by effect**: `curl -H "X-Api-Key: <contract key>" localhost:9696/api/v1/system/status`
   over the port-forward returns 200. A 401 means the adopted value is not the
   live one — re-run the ceremony, do not "fix" it in the contract.

**Re-ceremony trigger (must be known before it bites):** the key lives in
Prowlarr's sqlite. Any wipe of `/config` — deleting and recreating the PVC,
restoring the volume from an older snapshot, or a fresh `emptyDir`-style
misconfiguration — makes Prowlarr generate a **new** key on boot, while the
contract still holds the old one. Symptom: every consumer reading the contract
gets 401 while Prowlarr itself is healthy. Detection is cheap: step 7's
`/api/v1/system/status` call with the contract value. Recovery is steps 2–7
again, and the procedure is the same for a deliberate rotation performed in the
Prowlarr UI.

**Boundary:** nothing in `secrets/contract.yaml` is written by an agent, and no
token is fetched by an agent. Both are human actions under the per-operation
root-token rule.
