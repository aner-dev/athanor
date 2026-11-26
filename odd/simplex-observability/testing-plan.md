# Workload conformance plan — simplex observability (smp + xftp)

- **Feature:** `odd/tasks/simplex-observability.md` (S1-S6, T1-T10)
- **Engine / pinned version:** SimpleX SMP `simplexchat/smp-server:7.1.0.18` and XFTP
  `simplexchat/xftp-server:0.19.7` (`apps/simplex/base/smp/helm-release.yaml`,
  `apps/simplex/base/xftp/helm-release.yaml`); observability engines VictoriaLogs `v1.52.0`,
  OTel Collector contrib `0.177.0`, Grafana chart `13.2.7`
- **Lane:** `live` — every assertion below reads the real plane. No disposable lane can host
  them: the probes, the alert rules and the log pipeline are cluster-scoped objects, and the
  k3d lane provisions none of them.
- **Intake:** deployment-intent block absent — the evidence chain is
  `odd/tasks/simplex-observability.md` L1 plus the maps returned at lane open; the request is an
  observability integration, so there is no acquisition contract to intake.
- **Phase:** `post-exec full` — 2026-11-26. Rows landing after a merge that was still in flight at
  write time are `not-run`, never inferred.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | live cluster: `kubectl -n simplex exec deploy/{smp,xftp} -- cat /proc/net/tcp6` | L2 | 2026-11-26 | `smp` listens on **5223 only**, `xftp` on **8443 only** → there is no application metrics surface to scrape, so W7 is an N/A assertion rather than a missing scrape |
| F2 | live VMSingle: `probe_success{job=~"blackbox-simplex-.*"}`, `ALERTS{alertname="SimplexRelayDown"}` | L2 | 2026-11-26 | the pair answers 1; scaling `smp` to 0 turns it to 1-of-2 and fires the alert within 300 s; restoring resolves by 360 s. W2/W3 are proven, not asserted |
| F3 | `yq -r '.spec.values.dashboards.default."simplex-relay".json'` over `apps/observability/grafana/base/helm-release.yaml` | L2 | 2026-11-26 | 8 panels; every expression was queried against VMSingle before being drawn (`kube_pod_status_ready`, `kube_pod_container_status_restarts_total`, `container_memory_working_set_bytes`, `probe_duration_seconds` all return series for `namespace=simplex`) |
| F4 | `docs/conventions/scrape-contract.md` §7 + `scripts/check-scrape-labels.sh` | L2 | 2026-11-26 | the probe path is a second contract with four layers; the checker passes with 19 UNKNOWN, the relay's two included as pre-lane like 17 others |
| F5 | live VictoriaLogs `vl_http_requests_total` counters plus a 7-day count query; node `stat -c %A /var/log/pods` | L2 | 2026-11-26 | the pillar was empty for three independent reasons: exporter host absent, exporter path doubled, and `/var/log/pods` unreadable by uid 65532 |
| F6 | `rg 'OTEL_EXPORTER_OTLP\|4317\|4318' apps/` | L2 | 2026-11-26 | one OTLP client in the whole tree, and it is the forgejo-runner **metrics** sampler — zero trace emitters, which is what makes W8 an N/A assertion |
| F7 | `odd/tasks/otel-collector-exporter-paths.md:13,30` | L2 | 2026-11-09 (read 2026-11-26) | the wrong host was known and parked as a storage decision; the note proposed "prefix + corrected Service host", and the Service was later renamed to `vlogs-server`, invalidating that host |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| health / readiness endpoint | present | F1 — the daemons answer TCP on their VIP port; that socket is the health surface and `probe_success` is the assertion |
| authenticated status/version endpoint | absent | F1 — no second listener, no admin API |
| self-hosted API schema or docs surface | absent | F1 — the protocol is not HTTP; there is no OpenAPI or metrics route |
| structured logs + settable level | present | F5 — container stdout, collected by the OTel DaemonSet with `namespace`/`app` resource attributes |
| data model reachable over the API | absent | F1 — the store is opaque on the data claim |
| observable scan/reload trigger | present | F2 — a rollout rotates the pod and the probe/alert pair observes it within 5 minutes |
| upstream test suite asserting the same thing | absent | F1 — upstream's tests cover protocol behaviour, not this cluster's observability contract |

## 3. Decoupling check

- **Fix locus of every assertion below:** observability configuration (scrape objects, inventory,
  rules, dashboard, collector values) — never the `k8s-envelope`.
- **Envelope probes this plan is not repeating:** P1 holds the scrape-lane selector and label
  contract; P2 holds inventory-entry reachability from a reconciled root; P6 holds backup cadence.
  W1 checks that the relay's two rows exist with the right job names, which is a content assertion,
  not a reachability one.
- **Confirmed:** no assertion here appears in P1-P7, and P1-P7 contain nothing this plan claims.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|---|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Are both relay probes in the contract inventory? | `rg -c 'blackbox-simplex-(smp\|xftp)' tests/observability/expected-targets.yaml` | `2` | api-read | live | F4 | that the cluster job exists — P2 holds that |
| W2 | Does each relay probe answer truthfully? | `kubectl -n victoriametrics port-forward svc/vmsingle-athanor-metrics-db 18450:8428 &` then `curl -s 'http://127.0.0.1:18450/api/v1/query?query=sum(probe_success%7Bjob%3D~%22blackbox-simplex-.*%22%7D)'` | `2` | api-read | live | F2 | that the relay is healthy for a real client — T13 of the parent lane |
| W3 | Does the down alert discriminate? | `kubectl -n simplex scale deploy/smp --replicas=0`, wait 300 s, query `ALERTS{alertname="SimplexRelayDown"}`, then scale to 1 | `firing` then empty, `probe_success` 1-of-2 then 2 | lane-mutation | live | F2 | that a client notices the gap — a client-level assertion needs T13 |
| W4 | Is the dashboard complete and live-data-backed? | `yq -r '.spec.values.dashboards.default."simplex-relay".json' apps/observability/grafana/base/helm-release.yaml \| python3 -c 'import json,sys;j=json.load(sys.stdin);print(len(j["panels"]))'` | `8` | api-read | live | F3 | that Grafana renders it — the file provider is the contract |
| W5 | Do the relay's logs reach VictoriaLogs? | `kubectl -n victorialogs port-forward svc/vlogs-server 19430:9428 &` then `curl -s -G 'http://127.0.0.1:19430/select/logsql/query' --data-urlencode 'query=_time:1h namespace:simplex \| stats count()'` | `count(*) >= 1` — measured **35** on 2026-11-26 after a rollout, with `k8s.namespace.name=simplex` in the stream labels | log-assert | live | F5 | that no line was dropped between collector and store |
| W6 | Can the collector read the pod-log tree at all? | `kubectl -n otel-collector get pods -o jsonpath='{.items[0].spec.securityContext.supplementalGroups}'` | `[0]`, measured on the replacement pod 2026-11-26 | api-read | live | F5 | nothing — it is the permission itself |
| W7 | Is "no application metrics" a measured verdict? | `kubectl -n simplex exec deploy/smp -- cat /proc/net/tcp6` (and the same for `xftp`) | only `5223` / only `8443` | api-read | live | F1 | that upstream will never add a metrics endpoint |
| W8 | Is "no traces" a measured verdict? | `rg -c 'OTEL_EXPORTER_OTLP' apps/ \|\| echo 0` | `0` | api-read | live | F6 | that no future workload emits |
| W9 | Do the coverage rules exist in the evaluated set? | `rg -c 'SyntheticProbeBecameBlind\|synthetic_probes_blind:count' infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/` | `>=2` | api-read | live | F4 | that they fire on a real regression — that needs a deliberate break |
| W10 | Is the blind-probe census visible as a series? | the W2 query with `query=athanor:synthetic_probes_blind:count` | a numeric series, recorded by the `synthetic.coverage` group | api-read | live | F5 | that the number is *right* — it counts series, not health |

## 5. No testable surface

Deleted: §2 shows testable surfaces, so this block does not apply.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `accepted` |
| Assertions | 10 passed / 0 failed / 0 not-run |
| Unverifiable surfaces | none in §2 |
| Blocked assertions | none; W5/W6/W10 ran after the collector change reconciled (PR #1000) |
| Envelope verdict (not this plan's) | `CONFORMANCE_CLUSTER=live mise run testing:contract` → `INCOMPLETE`, PASS 4 / SKIP 3 (P4, P5, P7 are k3d-only; the live vehicle cannot satisfy them) |
| Pre-PR phase | `accepted` + envelope `INCOMPLETE` → **not a pass**, and the gap is named: P4 (CNP connectivity), P5 (storage) and P7 (payload projection) are k3d-only probes the live vehicle cannot satisfy |
