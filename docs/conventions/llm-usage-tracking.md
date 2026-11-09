# LLM Usage Observability — index and observability contract

**Status:** Index · **Date:** 2026-10-28 (combined: 2026-10-20 index + 2026-10-22 routing corrections)
**Scope:** the homelab-side observability plane for LLM usage.
**This document is NOT the source of truth.** It says what exists, where the
authority lives, and what this cluster is contracted to expose. It carries no
rotating prices, no pin verdicts, and no provider policy — those live in
`~/sysadmin` and are linked, never restated.

## 1. Why this document was demoted

This file used to claim source-of-truth status over model selection, pricing,
tracking schema, and notification wiring. It rotted: the price sheet matched
no real endpoint, the default model it named was not the one in use, and the
daily spend estimate was low by roughly 3x. The structural reason is simple —
the artifacts it described live **outside this repository**, so nothing here
could keep them in sync, and nothing here could verify them.

Authority now lives with the system that governs the artifacts:

| Concern | Canonical home |
|---------|----------------|
| Model/provider policy, paid-model allowlist, price ceiling, fail-closed rule | `~/sysadmin/docs/conventions/paid-model-policy.md` |
| The provider pin and how to verify it by effect | `~/sysadmin/docs/guides/pi-openrouter-pin.md` |
| Provider evaluation method and cost traps | `~/sysadmin/docs/guides/openrouter-provider-economics.md` |
| Pi / gentle-shell config (models, settings, profiles) | `~/sysadmin/configs/` |
| The harness spec and its watchers | `~/sysadmin/odd/tasks/openrouter-harness.md` |

`~/sysadmin` is the host-level sysadmin workspace (maintainer: `aner`); this
repository is the cluster repository. The two are separate clones with separate
review cycles — nothing in this repository is authoritative for `$HOME` state.

**Pointer rule:** when a fact is not about the cluster's observability plane,
this file links to its home and stops. It never restates the content of a
linked document, because a copy is a second copy that starts rotting the day
after it is written.

## 2. Routing architecture (stable) and measured workload facts (dated)

### 2a. Model routing has three layers

This is structure, not policy: file paths and layer responsibilities. It does
not name pins, prices, or defaults.

| Layer | File | Owns | Notes |
|-------|------|------|-------|
| 1 — Catalogue | `~/sysadmin/configs/gentle-shell-isolated/models.json` | Model definitions only: provider, model id, base URL, guards | Owns **no** default. The **only shared file**: `pi-config:apply` copies it to **both** homes |
| 2 — Default | `~/.gentle-shell/agent/settings.json` **and** `~/.pi/agent/settings.json` | `defaultProvider` + `defaultModel`, **per home** | Frozen into the running session at launch |
| 3 — Profile | `~/.gentle-shell/config/gentle-ai/profiles.json` **and** `~/.pi/gentle-ai/profiles.json` | The active profile's `orchestrator` entry | What `/gentle:profiles` shows; an apply writes it into layer 2 |

There are **two homes**, and they are not the same Pi: gentle-shell runs from `~/.gentle-shell/agent`, a plain `pi` invocation from `~/.pi/agent`. Editing one changes nothing about the other, and `~/sysadmin/configs/` — not either home — is the source of truth: hand-editing a live home is work the next `mise run pi-config:apply` reverts.

Two consequences:

- Adding a provider or pin to `models.json` changes **no** default. Layer 2 must be written explicitly (a profile apply, or the sysadmin `pi-config:apply`).
- A pin declared in `models.json` is **not selectable** unless it is also listed in `enabledModels`: the native `/model` picker is scoped by `enabledModels`, while `/gentle:models` reads `models.json` directly — so the two views legitimately disagree.

### 2b. The cost rule (method, not numbers)

Cost per 1M output tokens:

```
cost = R x (c x cache_read + (1 - c) x prompt) + completion
```

where `R` = prompt:output ratio and `c` = cache-hit fraction. Any "% cheaper" claim quoted without `R` and `c` is meaningless. Prices must be re-measured before any decision; see the sysadmin pin guide §3 for current per-endpoint numbers.

### 2c. Verified workload facts

These are the measured facts that make provider and cost decisions
non-obvious (measured 2026-10-18/19, OpenCode usage SQLite + OpenRouter
activity). They are recorded so no future reader repeats the mistakes that
cost real money.

| Fact | Value | Source |
|------|-------|--------|
| Cache-hit rate | **92.6%** | OpenCode usage SQLite + OpenRouter activity |
| Prompt : output ratio | **≈ 19 : 1** | same |
| Cost shape of the input half | the **cache-read** term dominates; uncached prompt is a minority of input cost | same |

**Consequence:** a provider is cheap or expensive mostly by its *cache-read*
price and its *output* price, not by its headline prompt price. The headline
prompt price is the least representative number on the model page.

## 3. Spend reality

Measured daily spend on the OpenRouter activity API is **$0.64–0.70/day**
(2026-10-18/19).

The previous figure in this document (`≈ $0.22/day`) was wrong by about 3x.
The error: it assumed `cacheRead` was free, then multiplied the remaining
prompt tokens by a headline price. Both halves of that were wrong — cache
reads are billed, and the headline price belongs to the cheapest endpoint, not
to the provider actually used.

**Rule:** never publish a spend estimate derived from catalog prices. Measure
it, date it, and re-measure it. A number without a date and a method is a
guess wearing a decimal point.

## 4. No price sheet

There is **no price table in this repository**, and there will not be one.
Prices rotate: one endpoint's completion price was observed moving measurably
upward within roughly two weeks — the exact numbers are recorded as evidence
in the sibling harness task, not here.

A dated price snapshot is allowed only as **labelled evidence** inside a
guide, and only with an explicit "re-measure before deciding" warning. The
rotating numbers themselves are not committed here.

## 5. External dependency: the host-side usage tooling

The following is an **external dependency with a named owner** — the host-level
sysadmin workspace (`~/sysadmin`, maintainer: `aner`). These paths live
**outside this repository** and are **not versioned here**:

- `~/bin/llm-usage` — usage query CLI (`today`, `week`, `month`, `top-sessions`, `top-models`, `alert`, `sync`, `init`)
- `~/bin/sync-opencode-usage.sh`, `~/bin/sync-openrouter-usage.sh` — collectors (cron `0 */6 * * *`, plus spend alert)
- `~/bin/init-llm-usage-db.sh` — database initializer
- `~/.local/share/llm-usage/usage.db` — the usage SQLite database and its schema
- `~/.config/opencode/opencode.json` — OpenCode does not read any Pi/gentle-shell config; its model choice lives here (note 2026-10-22: the `muse-spark-1.3-contributor-free` model older notes reference was **retired** from the Zen catalogue; configs still naming it will fail)

This repository does not mirror, vendor, wrap, or version any of it. If you
need to change one of them, the change belongs in the owning workspace. What
this repository owns is the **consumption** side: the metrics contract below.

The in-cluster alert sink (`apps/observability/ntfy/`, SOPS credentials per
ADR-029/ADR-071) is the delivery end of the spend/quota alerts; OpenRouter
webhook events (`usage_limit_reached`, `daily_spend_limit_reached`) point at
the configured ntfy topic.

## 6. Observability contract (this repository's part)

The cluster's share of the OpenRouter integration is the observability plane
only. Watchers and policy enforcement belong to `~/sysadmin` — the split
trigger in `docs/conventions/watcher-scripts.md` is met three times over
(three or more watchers, a shared library, and a secret store the cluster
repository must not see).

Contract:

1. **Transport.** The producer pushes to the cluster's metrics database
   over HTTP. Two endpoints are accepted; the first is the one verified
   end-to-end from the host (2026-10-20):

   - `POST http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/import`
     with one **VictoriaMetrics JSON line** per sample — the simplest
     transport for a shell producer:
     `{"metric":{"__name__":"llm_usage_spend_usd_total","source":"openrouter-api","model":"…"},"values":[0.42],"timestamps":[<unix ms>]}`
   - `POST http://vmsingle-athanor-metrics-db.victoriametrics.svc:8428/api/v1/write`
     with Prometheus remote write (snappy-compressed protobuf) — what
     `vmagent` itself uses.

   That endpoint is the ClusterIP of the `victoriametrics` namespace and is
   reachable from the host node (verified 2026-10-20: host → ClusterIP of
   `vmalert` and `blackbox-exporter` both answer 200). The write path holds
   no credential: the cluster never holds the OpenRouter key, and the
   producer never needs a cluster credential to push.
2. **Metric contract (v1).** Names, labels and units are stable; changing
   one is a breaking change to the dashboard and to the alert rules.

   | Metric | Type | Labels | Meaning |
   |--------|------|--------|---------|
   | `llm_usage_spend_usd_total` | counter | `source`, `model` | cumulative spend in USD |
   | `llm_usage_tokens_total` | counter | `source`, `model`, `kind` | tokens by kind (`input`, `output`, `reasoning`, `cache_read`, `cache_write`) |
   | `llm_usage_requests_total` | counter | `source`, `model` | request count |
   | `llm_usage_paid_tokens_total` | counter | `source`, `model`, `policy` | tokens billed to a paid model; `policy` is the producer's verdict (`allowed` / `denied`) against the host policy |
   | `llm_usage_free_quota_remaining` | gauge | `model` | remaining free-tier daily requests for a `:free` model |
   | `llm_usage_last_sync_timestamp_seconds` | gauge | `source` | producer liveness |

   `source` is `opencode` or `openrouter-api` — the two collectors the host
   tooling runs. The `policy` label exists so the **cluster never restates
   the allowlist**: the producer, which reads the policy SSOT, stamps the
   verdict; the alert rule only checks the verdict.
3. **A dashboard exists.** `apps/observability/grafana` provisions a
   dashboard for LLM usage (spend, tokens, cache-hit rate, model breakdown).
4. **Alerts exist on the conditions that matter** — daily spend over
   threshold, `:free` daily-quota exhaustion, and paid-model usage the
   producer flagged as `denied`. Rules are `VMRule` objects evaluated by the
   central `vmalert` and delivered through the in-cluster ntfy sink
   (ADR-029 / ADR-071).
5. **The producer stays outside the cluster.** The collectors live on the host
   (see §5); the cluster consumes their output. The cluster never polls the
   OpenRouter API with a cluster-held credential.

## 7. Maintenance rules

- **No prices, no estimates, no model decisions here.** Link instead (§1).
- **Every external path in this file says it is external** (§5).
- **Every measured number carries its measurement date and method** (§2c, §3).
- **When a linked document moves, fix the link here** — a dead pointer is the
  first symptom of the rot this rewrite exists to stop.
- Corrections are appended to the sibling harness task's `## Log` in
  `~/sysadmin/odd/tasks/openrouter-harness.md`; this file is updated to match,
  never used as the correction's home.

## 8. Reachability note (2026-11-09, measured)

The transport in §6 assumes the host reaches the ClusterIP **name**. Measured
2026-11-09 (PR #340 delivery): the host has **no cluster DNS**
(`.svc.cluster.local` does not resolve: `getent` 2, curl 6) but **does** route
to ClusterIPs (HTTP 200 to the IP directly). Producer pattern: resolve via
`kubectl` at runtime with an env override, DNS name as fallback. Precedent:
`~/bin/jev-shadow-push.sh` (`JEV_VM_IMPORT` + `kubectl get svc … -o jsonpath`).
Re-measure before assuming otherwise on a new host.

## Related

- `docs/conventions/watcher-scripts.md` — watcher placement and the
  cluster/host split trigger.
- `docs/conventions/ntfy-topics-and-auth.md` — the in-cluster alert sink.
- `docs/adr/029-sops-over-eso-openbao-for-alerting-path-observability.md` and
  `docs/adr/071-alerts-notifications-pipeline-record.md` — the alerting
  plane's secret and delivery decisions.
- `odd/tasks/llm-usage-observability.md` — the feature task that produced
  this rewrite (specs, evidence log, task state).

---
*Changelog: 2026-10-22 — corrected model routing to the three-layer model and replaced the stale free-tier selection, old price table and agent configuration with ZDR-verified pins, the cost formula plus crossover rule, and workload-shaped routing. 2026-10-28 — combined the 10-20 index form with the 10-22 structural corrections: architecture table, cost method, dated measurements and the observability contract stay; rotating prices, pin verdicts and provider policy live in `~/sysadmin` by link only.*
