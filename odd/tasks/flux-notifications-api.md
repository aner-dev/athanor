# ODD: Flux Notifications API — Flux → VMAlertmanager → ntfy pipeline

**STATUS: SUPERSEDED (2026-10-18) by [`odd/tasks/fix-alerts-pipeline.md`](fix-alerts-pipeline.md). Do not implement against this file.**

The adapter/bridge design recorded below is **REJECTED**. The read-only verdict of 2026-10-18 stands on stronger evidence than it was originally based on: Flux v2.9.1 has **no native `ntfy` provider type**, but `Provider.type: generic` already supports a `headers` key in the referenced Secret, which emits the required `Authorization` header with zero new components on the incident path (`https://fluxcd.io/flux/components/notification/providers/`). `src/flux2alertmanager/` must not be built, and routing Flux events through VMAlertmanager is rejected as well — it would make GitOps alerting depend on the metrics pipeline (ADR-029's circular-dependency argument, one level up).

**Remaining real work is owned by `odd/tasks/fix-alerts-pipeline.md`** — one feature covering all three pipeline members (ntfy auth/ACL plane, Flux notifications API, VMAlertmanager receivers), the Cilium lanes, the docs (`docs/guides/alerts-pipeline.md`, `docs/conventions/ntfy-topics-and-auth.md`, `apps/observability/ntfy/base/README.md`) and ADR-071 acceptance. This file is history only.

---

**Route:** dedicated worktree (branch `feat/flux-notifications-api`, base = current `main` HEAD at launch). Owns ONLY:
- `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml` (replace entirely)
- `infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-alertmanager-hmac.sops.yaml` (new)
- `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml` (extend)
- `src/flux2alertmanager/` (new: adapter Go service + k8s manifests)
- `infrastructure/controllers/core/system/flux-operator/base/observability/kustomization.yaml` (wire adapter)
- `docs/guides/observability-stack.md` (extend)
- `docs/guides/flux-notifications-api.md` (new)
- `docs/adr/071-alerts-notifications-pipeline-record.md` (accept + impl)
- `docs/adr/INDEX.md` (update)

**Zero overlap** with `fix/ntfy` (that track owns ntfy app: labels, deploy path, config, ports, CNP, PVC, auth wiring). This track owns **Flux→Alertmanager integration only**. Coordinate: `fix/ntfy` must land first (auth wired, single port 8080, Gateway route, probes green).

**Authorized by:** user 2026-XX-XX (this conversation). Implementation authorized in `feat/flux-notifications-api` worktree only; in this worktree stay read-only except this task file.

**Launch gate:** record `main` HEAD at launch; this task file committed single-file before worktree branches (ODD committed-base rule). L1→L4 green on touched kustomizations before any live apply; L6 never blind. `git status` clean except this task commit.

**TDD:** not applicable (declarative IaC + Go adapter). Verification = `kubectl kustomize`, `kubeconform`, `kubectl apply --dry-run=server` per touched kustomization + Go unit tests (`go test ./src/flux2alertmanager/...`) + post-reconcile end-to-end smoke test (`flux create alert` → ntfy delivery). No invented RED.

**Delivery strategy:** ~5 work-unit commits (A adapter code, B adapter k8s, C Flux Provider/Alerts, D VMAlertmanagerConfig extend, E docs). Conventional commits only, no attribution, no push (push/PR = user decision).

**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes ZERO edits before parallel scouts return file:line evidence — scouts return evidence only (sibling app-template patterns, VMAlertmanagerConfig schema, SOPS secret format, Flux Provider generic-hmac spec, ntfy webhook API), coordinator synthesizes. If no subagents available, execute inline in order and record the fallback.

**Scope constraint:** make Flux alerts route through VMAlertmanager to ntfy — NOTHING else. Explicitly OUT: ntfy app fixes (fix/ntfy), Forgejo provider changes, VMAlertmanager instance changes, Grafana, Loki, new CRDs.

**Reference:** ADR-029 (SOPS for alerting), ADR-071 (pipeline record), `docs/guides/observability-stack.md`, `docs/guides/testing-and-validation.md` L1→L6, Flux Notification Controller API v1beta3, VMAlertmanagerConfig CRD, ntfy Publishing API.

---

## Step 0 — verify pre-requisites (do NOT skip, all read-only)

**Hard gate: `fix/ntfy` merged + reconciled + probes green.**

1. `git log --oneline -3` on main; record HEAD. `git status --short` clean.
2. Confirm `fix/ntfy` delivered:
   - `kubectl kustomize apps/observability/ntfy/base | rg "openbao"` → zero hits
   - `kubectl get deployment ntfy -n ntfy -o jsonpath='{.spec.template.spec.containers[0].ports[0].containerPort}'` → `8080`
   - `kubectl get svc ntfy -n ntfy -o jsonpath='{.spec.ports[0].port}'` → `8080`
   - `kubectl get httproute -n ntfy` → exists, hostname matches `base-url`
   - `probe_success{job="blackbox-ntfy"}==1` AND `up{job="ntfy"}==1`
   - `ntfy-auth` secret exists in `flux-system` with `auth_header` (Bearer token)
   - VMAlertmanager webhook config in `alerts-manager-ntfy.yaml` has `authorization` header or `basic_auth` referencing secret
3. SOPS Age key available locally (`$SOPS_AGE_KEY_FILE` or `age-key.txt`).
4. `ntfy` topics `flux-alerts` and `flux-info` created with tokens in Vault (or confirm reusing `athanor-system`/`athanor-critical`).

**STOP and report if any mismatch — plan stale.**

---

## Specs (S# — quote user strings verbatim)

### S1: Adapter `flux2alertmanager` — stateless Go HTTP service
- **Endpoint:** `POST /webhook/flux` receives Flux generic-hmac payload (JSON)
- **Transform:** Flux event JSON → Alertmanager alert format (see Payload Mapping below)
- **Forward:** `POST http://vmalertmanager-vmalertmanager.victoriametrics.svc:9093/api/v2/alerts`
- **Auth:** HMAC verification on ingress (Flux Provider `generic-hmac` + shared secret); Bearer token on egress to VMAlertmanager (from SOPS secret)
- **Health:** `GET /healthz` → 200 OK; `GET /metrics` → Prometheus metrics (requests_total, duration, errors)
- **Config:** env vars `ALERTMANAGER_URL`, `HMAC_SECRET`, `VMA_BEARER_TOKEN`
- **Deployment:** 1 replica, `flux-system` namespace, resources: 10m CPU / 32Mi req, 100Mi limit

**Payload Mapping (Flux → Alertmanager):**
```go
// Flux generic event (example)
{
  "involvedObject": {"kind": "Kustomization", "name": "flux-system", "namespace": "flux-system", "apiVersion": "kustomize.toolkit.fluxcd.io/v1"},
  "severity": "info",
  "timestamp": "2026-03-05T10:00:00Z",
  "message": "Reconciliation finished in 5s",
  "reason": "ReconciliationSucceeded",
  "metadata": {"revision": "main@sha1:abc123..."},
  "reportingController": "kustomize-controller",
  "reportingInstance": "kustomize-controller-7c7b47f5f-abcde"
}

// Alertmanager alert (output)
{
  "labels": {
    "alertname": "FluxReconciliation",
    "source": "flux",
    "kind": "Kustomization",
    "name": "flux-system",
    "namespace": "flux-system",
    "severity": "info",
    "reason": "ReconciliationSucceeded",
    "reporting_controller": "kustomize-controller"
  },
  "annotations": {
    "summary": "Flux: Kustomization flux-system reconciled",
    "description": "Reconciliation finished in 5s\nRevision: main@sha1:abc123...",
    "runbook_url": "https://forgejo.athanor.local/athanor/homelab"
  },
  "generatorURL": "https://forgejo.athanor.local/athanor/homelab/commits/main",
  "startsAt": "2026-03-05T10:00:00Z"
}
```
- `severity` mapping: Flux `error` → `critical`; Flux `info` → `info` (configurable via env)
- `alertname`: `Flux{Kind}` (e.g., `FluxKustomization`, `FluxHelmRelease`)
- `source`: always `flux` (for VMAlertmanagerConfig routing matcher)

### S2: Flux Provider + Alerts (replace `flux-ntfy-alerts.yaml`)
```yaml
# Provider: generic-hmac → flux2alertmanager
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Provider
metadata:
  name: alertmanager
  namespace: flux-system
spec:
  type: generic-hmac
  address: http://flux2alertmanager.flux-system.svc.cluster.local:8080/webhook/flux
  secretRef:
    name: flux-alertmanager-hmac
  timeout: 10s
---
# Alert: errors only (pages)
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Alert
metadata:
  name: flux-errors
  namespace: flux-system
spec:
  providerRef:
    name: alertmanager
  eventSeverity: error
  eventSources:
    - kind: Kustomization; name: "*"
    - kind: HelmRelease; name: "*"
    - kind: GitRepository; name: "*"
    - kind: HelmRepository; name: "*"
    - kind: OCIRepository; name: "*"
  exclusionList:
    - "waiting for .* to be reconciled"
    - "Dependencies do not meet"
    - "retrying in .*"
---
# Alert: info (visibility, no page — routed to low-priority topic)
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Alert
metadata:
  name: flux-info
  namespace: flux-system
spec:
  providerRef:
    name: alertmanager
  eventSeverity: info
  eventSources:
    - kind: Kustomization; name: "*"
    - kind: HelmRelease; name: "*"
  exclusionList:
    - "reconciliation succeeded"
    - "no changes"
    - "waiting for .*"
    - "in progress"
```

### S3: SOPS Secret `flux-alertmanager-hmac.sops.yaml`
```yaml
apiVersion: v1
kind: Secret
metadata:
  name: flux-alertmanager-hmac
  namespace: flux-system
type: Opaque
stringData:
  token: "HMAC_SHARED_SECRET_64_CHARS_HEX"  # sops -e generates this
  # Used by: Flux Provider generic-hmac (HMAC verification) + flux2alertmanager (ingress validation)
```

### S4: VMAlertmanagerConfig extend (`alerts-manager-ntfy.yaml`)
**Add to existing `receivers`:**
```yaml
receivers:
  - name: "flux-webhook"  # optional: callback to adapter for webhook ack
    webhook_configs:
      - url: "http://flux2alertmanager.flux-system.svc:8080/webhook/ack"
        send_resolved: true
  # ... existing ntfy-critical, ntfy-system, ntfy-services receivers UNCHANGED
```

**Add to `route.routes` (before existing routes):**
```yaml
route:
  receiver: "ntfy-system"  # default fallback
  group_by: ["alertname", "namespace", "job"]
  group_wait: "30s"
  group_interval: "5m"
  repeat_interval: "12h"
  routes:
    # Flux alerts routing (NEW)
    - receiver: "ntfy-critical"
      matchers:
        - source = flux
        - severity = critical
    - receiver: "ntfy-system"
      matchers:
        - source = flux
        - severity = warning
    - receiver: "ntfy-services"
      matchers:
        - source = flux
        - severity = info
    # ... existing VM routes (infrastructure, security, apps) UNCHANGED
```

### S5: Adapter k8s manifests (`src/flux2alertmanager/k8s/`)
- `deployment.yaml`: Deployment + Service (port 8080), `flux-system` ns, probe `/healthz`
- `kustomization.yaml`: resources + commonLabels `app.kubernetes.io/name: flux2alertmanager`
- Wire into `infrastructure/controllers/core/system/flux-operator/base/observability/kustomization.yaml`

### S6: Documentation updates
- **S6a** `docs/guides/observability-stack.md`: add "Flux GitOps Alerts" section (topology, Provider, Alerts, Adapter, routing)
- **S6b** `docs/guides/flux-notifications-api.md` (new): full impl guide (arch, manifests, secrets, testing, troubleshooting)
- **S6c** `docs/adr/071-alerts-notifications-pipeline-record.md`: Status → Accepted (Option A), add Implementation section
- **S6d** `docs/adr/INDEX.md`: update 071 status + link flux-notifications-api guide

---

## Tasks (T# — one line each: ID, linked S#, route, commit)

| ID | Specs | Route | Commit message |
|----|-------|-------|----------------|
| **T1** | S1 | delegated writer (Go + k8s) | `feat(flux2alertmanager): add Flux→Alertmanager adapter service` |
| **T2** | S5 | inline (k8s manifests) | `feat(flux2alertmanager): add k8s deployment + service + kustomization` |
| **T3** | S2 | inline (Flux manifests) | `feat(flux): replace ntfy Provider with Alertmanager generic-hmac` |
| **T4** | S3 | inline (SOPS secret) | `feat(flux): add SOPS HMAC secret for Alertmanager integration` |
| **T5** | S4 | inline (VMAlertmanagerConfig) | `feat(vmalertmanager): extend routing for Flux alerts via ntfy` |
| **T6** | S6a | inline (docs) | `docs(flux): add Flux GitOps alerts to observability stack guide` |
| **T7** | S6b | inline (docs) | `docs(flux): add Flux Notifications API implementation guide` |
| **T8** | S6c | inline (docs) | `docs(adr): accept 071 - Flux→VMAlertmanager→ntfy pipeline implemented` |
| **T9** | S6d | inline (docs) | `docs(adr): index 071 accepted + flux-notifications-api guide` |
| **T10** | — | inline (validation) | `test(flux): end-to-end alert delivery Flux→ntfy verified` |

**Task ordering:** T1→T2→T3→T4→T5→T10→T6→T7→T8→T9 (adapter first, then wiring, then validation, then docs)

---

## Log

**L1** (original request): "feat/ntfy esta ejecutandose, pero creo que el 'alerts pipeline' del cluster no esta del todo checkeado. Asi que, quiero planear un ODD de flux notifications API implmenetation. Tira un explore read-only thorough y fetchea flux docs para analizar un posible ODD para mejorar ese aspecto/area de la alerts pipeline del cluster (flux+ntfy+VMAlertmanager)"

**L2** (decision): Option D selected (Flux → flux2alertmanager adapter → VMAlertmanager → ntfy). Rationale: reuses existing VMAlertmanager hub, enterprise routing (grouping, inhibition, silences), ADR-029 native SOPS compliance, single pane of glass for all alerts.

**L3** (pre-req confirmed): `fix/ntfy` must land first (auth wired, port 8080 unified, Gateway route, probes green). This ODD starts only after `fix/ntfy` merged + reconciled.

**L4** (auth model): Flux Provider `generic-hmac` + shared secret (SOPS) → adapter validates HMAC → adapter forwards to VMAlertmanager with Bearer token (SOPS) → VMAlertmanagerConfig routes by `source=flux` + `severity` → ntfy topics.

**L5** (payload mapping defined): Flux event JSON → Alertmanager alert with labels `source=flux`, `kind`, `name`, `namespace`, `severity`, `reason`; annotations `summary`, `description`, `runbook_url`.

**L6** (docs strategy): Document after implementation (cognitive-doc-design). 4 doc tasks integrated in plan, post-validation.

---

## Acceptance criteria

- `kubectl kustomize` all touched kustomizations: `kubeconform` + `kubectl apply --dry-run=server` clean
- `go test ./src/flux2alertmanager/...` passes (unit: transform, HMAC, forward)
- Post-reconcile:
  - `flux create alert --name test-error --severity error --kind Kustomization --name flux-system` → ntfy `athanor-critical` (priority 5) received
  - `flux create alert --name test-info --severity info --kind HelmRelease --name test-app` → ntfy `athanor-services` (priority 2) received
  - VMAlert test alert (`amtool alert add test_vm_alert severity=critical`) → ntfy `athanor-critical` still works
- `probe_success{job="blackbox-flux2alertmanager"}==1` (new probe for adapter health)
- `up{job="flux2alertmanager"}==1`
- ADR-071 Status: Accepted; ADR-029 implemented via this pipeline
- Diff owns ONLY paths in Route; no ntfy app changes, no Forgejo changes, no VMAlertmanager instance changes

---

## Risk

**Risk: item 3 (changing contracts others consume)** — Flux Provider/Alert manifests change; existing `flux-ntfy-alerts.yaml` is replaced entirely. Mitigation: old manifests backed up in git history; new Provider uses same `flux-system` namespace; Alert names changed (`flux-error-alerts` → `flux-errors`, `flux-info-alerts` → `flux-info`) — no consumer depends on Alert names.

**Risk: item 6 (no test would catch regression)** — End-to-end alert delivery is integration, not unit. Mitigation: T10 mandatory smoke test (`flux create alert` → ntfy) documented in runbook; probe + scrape metrics provide ongoing signal.

**Risk: item 2 (security)** — HMAC secret in SOPS; Bearer token to VMAlertmanager in SOPS. Mitigation: ADR-029 compliant; secrets never in plaintext Git; Age key rotation runbook unchanged.

---

## Verification evidence (per task)

| Task | Evidence |
|------|----------|
| T1 | `go test ./src/flux2alertmanager/... -v` output; `go build` succeeds |
| T2 | `kubectl kustomize src/flux2alertmanager/k8s` renders Deployment+Service; `kubeconform` clean |
| T3 | `kubectl kustomize infrastructure/controllers/core/system/flux-operator/base/observability/provider-api` renders Provider+Alerts; `kubeconform` clean |
| T4 | `sops -d flux-alertmanager-hmac.sops.yaml` shows `token`; `kubectl apply --dry-run=server` clean |
| T5 | `kubectl kustomize infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts` renders Config with Flux routes; `kubeconform` clean |
| T6-T9 | `git diff docs/` shows only additive changes; links resolve |
| T10 | `flux create alert` commands executed; ntfy messages received on phone; screenshots in PR |

---

## Next step

1. Wait for `fix/ntfy` merge + reconcile + probes green
2. Create worktree `feat/flux-notifications-api` from `main` HEAD
3. Commit this task file as single-file conventional commit
4. Launch T1 (delegated writer: adapter Go code + tests)