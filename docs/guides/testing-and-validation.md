# Testing & Validation

Contract: **validation** proves manifests are correct *before* Flux reconciles;
**testing** proves the cluster behaves *after* it does. Different questions,
different runtimes, documented in one place so agents know what "done" requires.

Status vocabulary: **gate** (must pass, blocks progress), **signal** (report-only,
advisory), **planned** (agreed, not implemented).

## Validation layers (pre-reconcile)

Every layer runs without a cluster, except L6. Lower layers go green first —
upper layers SKIP what lower layers reject (see `scripts/validate-kustomize.sh`,
`scripts/validate-kubeconform.sh`).

| Layer | Question it answers | Tool | Status |
|---|---|---|---|
| L1 syntax | Is the YAML well-formed? | `yamllint` via `scripts/validate-yaml.sh` (Phase 1) | Signal (pilot closed GO) |
| L1 extended | Do Flux/Kustomize fields resolve against schemas? | `yayamlls` via `scripts/validate-yaml.sh` (Phase 2, [tracker](../../odd/tasks/yayamlls-layer1-pilot.md)) | Signal (pilot closed GO) |
| L2 render | Does every Kustomization build? | `kustomize build` via `scripts/validate-kustomize.sh` | Gate |
| L3 schema | Are rendered objects valid against their schemas? | `kubeconform` via `scripts/validate-kubeconform.sh` (gate); `flux-schema` via `scripts/validate-fluxschema.sh` (GO verdict, ecosystem-wired; cutover is a separate task, [tracker](../../odd/tasks/flux-schema-migration-pilot.md)) | Gate + signal |
| Policy | Are valid objects SANE (non-root, read-only FS, no `latest`)? | `kube-linter`, report-only pilot ([tracker](../../odd/tasks/kubelinter-policy-pilot.md)) | Signal |
| L6 server-side | What WOULD change if Flux reconciled now? | `flux diff` / server dry-run (needs kubeconfig; never runs blind in CI) | Planned |

Notes:

- **L2 has three outcomes, and the difference is the point.** PASS builds. FAIL is
  either a real render error or a `kustomization.yaml` whose content is a Flux
  Kustomization custom resource: that file shadows the kustomize config, can never be
  built or applied from its path, and says so instead of echoing kustomize's
  `unknown field "spec"`. SKIP (empty placeholder) is a file that declares no
  resources at all — 0 bytes or comments only — i.e. parking, reported and counted
  rather than silently passed.
- **Both validators carry their own gate step.** `scripts/validate-kustomize.sh` and
  `scripts/validate-kubeconform.sh` are policy surfaces in their own right (which file is
  parking, which failure is a placement error, which document is pre- or post-decryption),
  so each has a fixture harness in `tests/scripts/` that runs as a gate step in the same
  job, before the validator it guards. A rule regression is named there instead of
  surfacing as a confusing gate failure.
- **L3 validates post-SOPS, as Flux applies it.** A SOPS-encrypted manifest carries a
  top-level `sops:` envelope that FluxCD strips during reconcile
  (`spec.decryption.provider: sops`), so `scripts/validate-kubeconform.sh` removes it
  from the rendered bundle before schema validation. Stripping the envelope is not a
  blanket exclusion: SOPS-shaped secrets are the *required* shape on the alerting
  path (ADR-029, ADR-071), and a genuinely invalid object still fails `-strict`.
  **Known limit:** the strip is document-scoped, not layer-aware — it does not check
  that the document lives under a Kustomization with `spec.decryption` enabled, so a
  SOPS file misplaced into a non-decrypting layer (01-crds, 04-configs, flux-system)
  would pass here and only fail at reconcile. A layer-aware guard is an open
  follow-up, not part of #107.
- Policy lints source manifests and vendored charts, NOT the rendered bundle:
  `HelmRelease` objects are opaque until Flux renders them server-side.
- The hardening rules policy enforces live in
  [public-app-hardening-standard](public-app-hardening-standard.md) —
  the linter operationalizes that document, it does not invent rules.

## Testing (post-reconcile)

Smoke tests in `tests/` run against the live cluster. They prove behavior,
not correctness — validation above already proved that.

### Behavioral layer (L6) — the observability plane

Static gates cannot answer the two questions that decide whether the metrics
plane is actually alive: **is the target up**, and **did the data arrive**.
They are answered here, against the live cluster, never in CI (no kubeconfig,
no cluster access in any job — see `.forgejo/workflows/pr-gate.yaml`).

| Layer | Question it answers | How | Status |
|---|---|---|---|
| L6 targets | Which scrape jobs resolve zero targets, and which are DOWN? | `vmagent /targets` diffed against `tests/observability/expected-targets.yaml` | planned |
| L6 liveness | Is the target up and scraped? | `up{job="X"}` against the live VMSingle | planned |
| L6 pipeline | Is the remote-write queue draining? | `vm_persistentqueue_bytes_pending` | planned |
| L6 rules | Did an alert fire and reach the notifier? | `vmalert /api/v1/rules` + Alertmanager | planned |
| L6 backup | Did the snapshot land, and is it fresh? | snapshot object in `s3://athanor-backups/victoriametrics/`; `kube_cronjob_status_last_successful_time` | planned |

Status `planned` means the check is agreed and specified but has not yet
proven itself end to end. A row is promoted to `signal` only after it has
produced a real verdict on a real reconcile; a row that cannot be run
reliably stays `planned` rather than being quietly dropped.

The L6 target diff is the acceptance gate for the scrape plane: zero
inventory jobs at `0/0`, and every remaining `DOWN` explained with a reason.
A job at `0/0` is a broken binding (see
[scrape-contract.md](../conventions/scrape-contract.md)); a job at `0/1` is a
reachable target that failed to answer.

**Pre-merge substitute.** Until a branch lands on `main`, Flux reconciles
`main` only and these questions are unanswerable for branch content. The
strongest available substitute is `kubectl apply --dry-run=server` of the
rendered overlay: it proves the API server accepts every object, and nothing
about behaviour. `flux diff` does not help here — it compares the cluster
against the Flux artifact of `main`, so it cannot see branch content.

## Storage Smoke Testing (Longhorn)

### The Objective
To verify that the Container Storage Interface (CSI) can successfully provision, attach, and mount block devices to a workload on a non-systemd (Artix) host.

### The Test Manifest (`tests/storage/longhorn-smoke-test.yaml`)
I utilize a "Pod + PVC" combination to test the full lifecycle of a volume:
1. **PVC Creation:** Triggers the Longhorn Provisioner.
2. **Pod Scheduling:** Triggers the Longhorn Attacher.
3. **Mounting:** Triggers the Longhorn CSI plugin to handle mount propagation.
4. **I/O Operation:** A shell loop writes timestamps to ensure the Data Plane is writable.

### Validation Commands
```bash
# 1. Verify Binding
kubectl get pvc smoke-test-pvc -n default

# 2. Verify I/O (The "Timestamp" Check)
kubectl exec storage-checker -n default -- cat /mnt/data/test.log
```
