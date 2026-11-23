# ODD Task: x402 + OWS Finance Integration
Status: Closed. Date: 2026-11-24 (superseded by `odd/tasks/x402-testnet-closeout.md`).
Branch `feat/x402-testnet-closeout` based on `forgejo/main`.
Lane: live (historical plan; current execution in the closeout task).

**Feature:** `x402-finance-integration`
**Created:** 2026-01-16

---

## Specs

- **S1** Deploy self-hosted x402 facilitator (`x402-facilitator-local`) on Base mainnet with USDC eip-3009 settlement, as a GitOps-managed K8s workload in namespace `finance-hub`.

- **S2** Implement outbound payment client (`agent-x402`) using `ows-pay` crate that reads OWS vault from PVC, enforces OWS policies, and pays for x402-gated services.

- **S3** Monetize at least one internal API endpoint using `x402-axum` middleware with dynamic pricing, settling via the self-hosted facilitator.

- **S4** All components observable: VictoriaMetrics metrics (`x402_*`), RustFS audit logs, Cilium CNP egress restrictions, SOPS/ESO secret management.

- **S5** End-to-end verified: agent pays testnet x402 service → settlement confirmed; protected endpoint returns 402 → payment → 200.

---

## Tasks

| ID | Specs | Route | Description | Status |
|----|-------|-------|-------------|--------|
| **T1.1** | S1 | Inline | Create `apps/x402-facilitator/base/` Kustomize manifests (HelmRelease, CNP, Route, ExternalSecret, OCIRepository) | ✅ Done |
| **T1.2** | S1 | Delegated Writer | Write facilitator binary `src/x402-facilitator/main.rs` (Axum + x402-facilitator-local, config from SOPS) | ✅ Done (commit b9056e52 + fix 68bb14ed) |
| **T1.3** | S1 | Inline | Dockerfile + Forgejo registry push (mise task) | ✅ Done — pushed to forgejo.athanor.local:9443/athanor/x402-facilitator@sha256:dbf4efdbdd72cf23233e33468a706c01d57d647d085d0884b6d23f06605253fd |
| **T1.4** | S1 | Inline | SOPS secret for RPC URLs + receiver address; ConfigMap for scheme config | ✅ Manifests done (ExternalSecret created), secret payload in OpenBao pending |
| **T1.5** | S1 | Inline | Deploy facilitator; verify `/api/supported` and `/api/health` | ⏳ Blocked on T1.3 push + T1.4 secret payload |
| **T2.1** | S2 | Delegated Writer | Create `src/agent-x402/` crate with `ows-pay` integration |
| **T2.2** | S2 | Inline | K8s Job/CronJob manifest mounting OWS PVC, running payment CLI |
| **T2.3** | S2 | Inline | Policy enforcement: check `max_value_per_tx` + `daily_spending_limit` before `ows_pay::pay` |
| **T2.4** | S2 | Inline | RustFS audit log upload (JSONL: timestamp, url, amount, network, tx_hash, status) |
| **T2.5** | S2 | Inline | Test: pay x402.org testnet endpoint → verify on-chain |
| **T3.1** | S3 | Delegated Writer | Add `x402-axum` middleware to `apps/forgejo-runner` (or new `src/premium-api`) |
| **T3.2** | S3 | Inline | Dynamic pricing callback (tier-based: premium vs standard) |
| **T3.3** | S3 | Inline | Settlement timing: `settle_after_execution` for idempotent GET; `settle_before_execution` for mutations |
| **T3.4** | S3 | Inline | Integration test: 402 → pay → 200 |
| **T4.1** | S4 | Inline | VictoriaMetrics PrometheusRules: `x402_payments_total`, `x402_settlement_latency_seconds`, `x402_errors_total` | ✅ ServiceMonitor + PrometheusRule created |
| **T4.2** | S4 | Inline | Alert: settlement failure rate >5% over 5m | ✅ Alert rule in PrometheusRule |
| **T4.3** | S4 | Inline | Reconciliation CronJob (boot + hourly `x402 payments sync-all`) | ⏳ Pending |
| **T4.4** | S4 | Inline | Runbook: `docs/guides/x402-operations.md` | ⏳ Pending |

---

## Log

- L1 (user, verbatim, 2026-01-16): "deep analysis & execution plan for x402 integration with OWS and personal finance infra".
**L1** (2026-01-16) User requested deep analysis & execution plan for x402 integration with OWS and personal finance infra. Research completed: `docs/research/x402-ows-integration.md` covers facilitator options, ows-pay crate, middleware, deployment architecture, risk matrix, and 16-task execution plan.

**L2** (2026-01-16) Fix round: dummy signer → env var (F1), removed broken Metrics Clone (F2), removed dead test_default (F3). Commit 68bb14ed.

**L3** (2026-01-16) T1.1 manifests created: `apps/x402-facilitator/base/` (namespace, HelmRelease, CNP, ExternalSecret, ServiceMonitor, PrometheusRule, Probe). T1.3 Dockerfile + .containerignore created at `apps/x402-facilitator/`. T1.4 ExternalSecret manifest created referencing `k8s/finance-hub/x402-facilitator` in OpenBao. Binary builds and passes tests. Image push blocked on Forgejo registry gateway (403) — requires port-forward workaround + CI token.

---

## Acceptance Criteria

- [ ] Facilitator pod Running in `finance-hub`, `/api/supported` returns Base mainnet + USDC
- [ ] `agent-x402` Job completes: pays testnet x402 service, logs settlement to RustFS
- [ ] Protected endpoint: `curl` without payment → 402; with payment → 200 + `PAYMENT-RESPONSE` header
- [ ] Metrics visible in VictoriaMetrics: `x402_payments_total{status="success"} > 0`
- [ ] CNP allows facilitator egress only to configured RPC endpoints
- [ ] All secrets via SOPS/ESO; no plaintext in manifests
- [ ] Runbook exists and covers: facilitator restart, RPC failover, key rotation, reconciliation

---

## Delivery Strategy

`ask-on-risk` (default). Forecast ~350 authored lines across 4 work-unit commits:
1. Facilitator manifests + binary (T1.1–T1.5)
2. Outbound client + tests (T2.1–T2.5)
3. Inbound monetization (T3.1–T3.4)
4. Observability + runbook (T4.1–T4.4)

Each commit includes tests/docs. No chained PR expected unless forecast exceeded.

---

## Verification Evidence (per task)

| Task | Evidence |
|------|----------|
| T1.5 | `curl -s http://x402-facilitator.finance.svc:8080/api/supported | jq` |
| T2.5 | RustFS object `audit/x402/2026-01-16/...jsonl` with `status: "completed"` |
| T3.4 | `curl -H "X-PAYMENT: ..." https://api.yourdomain.com/protected` → 200 |
| T4.1 | `vmctl query instant 'x402_payments_total'` returns series |
| T4.3 | `kubectl get cronjob -n finance-hub x402-reconcile` |

---

## Risk Line

Risk: item 1 (data/irreversible — on-chain settlements) + item 3 (contracts — facilitator API consumed by agents/middleware). Verification: independent `gentle-ai-verify` on facilitator settlement logic (T1.2, T1.5) and middleware integration (T3.1, T3.4).

---

## Delegation Mandate

**Writer trigger** on T1.2 (facilitator binary, ~100 lines), T2.1 (agent crate, ~80 lines), T3.1 (middleware integration, ~50 lines) — 3 non-trivial files across 2+ independent units. Launch parallel writers for each unit. Coordinator synthesizes only after scouts return file:line evidence.

**Mapping trigger** on facilitator scheme config (T1.4) — requires understanding x402-types config schema, chain registry, scheme registry. Delegate narrow exploration.

**Preparation trigger** — reading x402-rs crate docs, ows-pay source, facilitator-local examples before writing. Delegate with writer.

---

## TDD Mode

**Enabled** — source: project convention (Rust crates with `cargo test`). Runner: `cargo test --workspace`.

- T1.2: RED test for `/api/supported` handler before implementation
- T2.1: RED test for `ows_pay::pay` mock flow before CLI
- T3.1: RED test for middleware 402→pay→200 flow before integration
