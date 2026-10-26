# victorialogs — deploy VictoriaLogs + OTel Collector agent (logs leg, shipper included)

Logs leg is greenfield (`kubectl` only, zero engine). This feature deploys VictoriaLogs single-node (local-disk-first, no S3 hot path) and the vanilla OTel Collector as DaemonSet agent, which doubles as the log shipper (filelog → VL) plus the OTLP metrics path (→ vmsingle, live today). No gateway yet — gateway lands with traces.

Branch `feat/victorialogs` from `forgejo/main` `2933c45a`. Delivery: `single-pr`. Test runner: none (declarative manifests; mechanical gates only).

## Problem

No log aggregation exists. The boring, stack-native answer (research 2026-10-26, Engram `architecture/observability-logs-traces-direction`): VL over Loki (local-disk-first, same idioms as the settled VM plane, official Grafana plugin, LogsQL + LogQL converter) and over GreptimeDB (logs-second-class, SQL-only Grafana). Collector agent replaces the undecided Promtail-vs-Alloy question: one OTLP/filelog agent, vendor-neutral.

## Specs (decisions pre-made — execute, don't re-litigate)

- **S1** Engine: VictoriaLogs, Helm chart `victoria-logs-single` (pin exact version at execution, record here). Namespace `victorialogs`, zone `observability`, labels per contract + ntfy mold (`metrics-scrape`, `s3-client` only if backup enabled). Storage: `longhorn-strict-local`, 10Gi, retention 7d (mirror `metrics-db-vmsingle.yaml` idioms, not values).
- **S2** Shipper = OTel Collector agent, **vanilla contrib** (not Alloy — one collector, no Grafana coupling), upstream chart pinned. DaemonSet: receivers `filelog` (container stdout, `app`/`namespace` attributes mandatory) + `otlp`; exporters `otlphttp` logs → VL and metrics → `http://vmsingle-athanor-metrics-db.victoriametrics.svc.cluster.local:8428/opentelemetry/...`; NO gateway Deployment in this feature.
- **S3** "ODD para ahorrar las decisiones en runtime" — the only runtime questions allowed are mechanical (pinned versions, chart value keys, exact PVC size after measuring). Any product/shape deviation (different chart, S3-live, gateway now) is a scope-proposal: stop, record, ask.
- **S4** Shared-file freeze: until `fix/grafana-admin-secret` is merged, touch ONLY new paths (`apps/observability/victorialogs/*`, collector new dir, this doc). `secrets/contract.yaml`, allowlist, `apps/kustomization.yaml`, grafana `helm-release.yaml` are frozen. After that merge: rebase onto `forgejo/main`, `check-base-integrity --all`, then shared hunks (aggregator pin, VL datasource entry in Grafana values, S3-backup payload if the audit demands one).
- **S5** S3 backup (same slice, own task): CronJob mirroring `storage/metrics-backup.yaml` → `s3://athanor-backups/victorialogs/`; reuse the settled RustFS S3 config contract by reference — if the audit requires a NEW payload, add it per §11 (never a manifest-only shortcut).
- **S6** Gates before PR: kustomize build of both overlays, L1→L4 touched-only, `bao:audit` (+`--live` if any K1 added) 0 errors, `check-base-integrity --base forgejo/main --all`, no plaintext values. `Risk: none` — new paths only; shared hunks are additive post-rebase (re-evaluate at that task).

## Tasks

- T1 [ ] S1 — Fase-0: record `fix/grafana-admin-secret` merge state (merged? if not, freeze holds), pin `victoria-logs-single` + collector chart versions, confirm storage class `longhorn-strict-local` exists live. Route: inline. Read-only.
- T2 [ ] S1 — VL base: `apps/observability/victorialogs/{base,production}/` molde ntfy (namespace, helm-release pinned, storage PVC, networking CNP with log-ingest lane, observability scrape/probe/rules, security only if creds needed). Route: delegated (2+ non-trivial files, disjoint surfaces).
- T3 [ ] S2 — Collector agent DaemonSet + pipelines (filelog→VL, OTLP metrics→vmsingle); verify config renders, no gateway. Route: delegated (disjoint from T2).
- T4 [ ] S5 — S3 backup CronJob mirror; or defer with reason + tracking if S3 shape blocks. Route: inline.
- T5 [ ] S4,S6 — Post-grafana-merge ONLY: rebase, shared hunks (aggregator, Grafana VL datasource), full gates, single PR via `tea` (user-gated push/PR/merge). Route: inline.

## Log

- L1 (user, verbatim, 2026-10-26): "crea el worktre con el ODD commiteado y demas. Orienta el ODD para ahorrar las decisiones por mi parte en runtime, asi el agente ejecuta lo mas directo posible."
- L2 (decision, 2026-10-26): single-pr `feat/victorialogs`; agent = vanilla contrib (Alloy rejected: one collector only); gateway deferred to traces; shared-file freeze until grafana fix merges; datasource + aggregator hunks gated on that merge (T5).
- L3 (evidence, 2026-10-26): worktree created `wt switch --create feat/victorialogs --base forgejo/main --no-cd`, HEAD `2933c45a`; research verdict VL-first (Engram `architecture/observability-logs-traces-direction` id 1155).
