# OCR Review Demand & Shape — spend, maintenance, deployment (2026-11-27)

Companion to `docs/audits/PR_REVIEW_FUNCTIONALITY_AUDIT_2026-11-26.md`.
Scope: what the bot costs, what it costs to own, and where it lives.
All figures citable; unknowns marked UNVERIFIED. Prices are OpenCode Go
effective unless stated; OpenRouter figures are reference only (no OR balance).

## 1. Spend reference

Session anchor: a full Gentle Shell session (~340K in + 63K out) costs
~$0.008–0.014 real money on Go effective prices (any of the three
candidate workers). **One ocr review costs about one session like this one.**

| Source | Tokens/review | $/PR | Notes |
|---|---|---|---|
| AACR-Bench rerun (fdeinterviews, 2026-11-12) | 352K–422K by model; Claude Code burns 5.4–14.7× more on the same PR | ~$1.20 illustrative at $3/M list (not a bill) | arXiv 2601.19494 |
| takezou, 90-line TS diff, GLM Flash | 57.7K total, 12.9K out (mostly thinking duplicated per comment), 4m52s | ~$0.002 Go effective | 2026-11-17 |
| Aliyun 7-tier bench, 64-line module | output dominates; thinking billed as output | ¥0.0007 → ¥0.4048 (545× spread) | 2026-09-16 |
| Evobug prod, 28-file review | — | $0.271 (two DeepSeek endpoints) | glue comment |
| Ceiling case (ocr #1813) | qwen-max via company gateway | 15–30 min wall-clock | timeout × rounds |

Cost scales with **files changed** (each file spawns completions carrying the
whole file as context), not lines. Re-reviews are cheap: ~85% prompt-cache
hit is typical. Go-effective recompute @334K–743K + 16K out: DeepSeek
off-peak $0.006–0.012, Spark $0.006–0.013, GLM Flash $0.010–0.020, Qwen
Flash $0.019–0.040, Qwen Max $0.51–1.06 (reject).

Monthly projection at 100 PRs/mo: **$1–3 real**, ~$8–12 list-charge
against a $60 allowance (~3000–6000 PRs headroom). **LLM spend is noise.**
CodeRabbit calibration for contrast: no tokens/PR published; its unit is
the review event (1 per open, 1 per push) with hourly refills by tier.

## 2. Maintenance & config demand

| Recurring task | Cadence (evidence) |
|---|---|
| Bump `OCR_VERSION` + image tag (one unit by design) | upstream ships ~2/week; realistic floor monthly |
| Smoke the JSON contract per bump (`path/start_line/end_line/category/severity`) | every bump — 1.13.8 removed `--tools` overrides, 1.13.9 changed `session list` null→[] |
| Revalidate on model change (4.8 < 4.6 same harness: F1 17.9 vs 25.1) | per model/provider change + quarterly spot |
| Per-language rules + excludes (upstream adds langs without security sections) | quarterly |
| Secrets (`ocr-bot` PAT + LLM key, 90d rotation) | quarterly |
| Image rebuilds (~230 MB: Bun + git ≥2.41 + node for actions/checkout) | per Dockerfile/glue change |
| Latency budget (ceiling 15–30 min/PR; default 8 workers) | design once; cap concurrency at 1 here |

Steady state: **~1–2 h/mo** + ~1 session initial build. Config demand is
bounded and enumerable: 1 contract row + ESO, 1 SIGNAL workflow with path
filter, 1 runner label + digest, 1 concurrency group, cost knobs. Nothing else.

## 3. Deployment shape — no Kubernetes enveloping

- **CodeRabbit SaaS:** zero infra on your side (GitHub App + webhooks to their cloud).
- **CodeRabbit self-hosted (Enterprise, 500+ seats):** their container in your environment, your webhooks in, your LLM out. Never something you build pod by pod.
- **ocr:** CLI only, no daemon/server mode. Prod shapes are **CI job on existing runners** or **per-dev CLI** (`ocr review`, editor skills). Evidence for a long-lived k8s ocr workload: none found. The only long-lived shapes in the wild centralize queue/audit across many repos (community managers) — a different problem.

Homelab verdict: **no Deployment, Service, PVC, or backup object.** The
"cluster integration" is one runner label + digest and one workflow file per
repo. Per-dev CLI and CI job coexist — same binary, two invocations.

Two preconditions before any pilot job runs: the Go-key credential path
(single-home-key doctrine) and the runner leaving its trunk-wide `conmon`
red (every job on every PR incl. `main` fails at container start as of
2026-11-27 — baseline, not signal).

## Measured pilot datapoint (2026-11-28, PR #1068, run 1876)

Predicted vs observed: the research projected cents per PR ($0.010–0.020
Go-effective at 334K–743K tokens) and warned of 15–30 min worst case.
Observed on a comment-only yellow diff: **9,663 tokens** (8,286 in /
1,377 out / 3,136 cached, 38% input hit), **9 s**, **~$0.0002**. The
Break-even formula in S5 of the feature doc was written for a full-size PR;
this datapoint is a *floor*, not the mean. Need N>=10 mixed diffs before the
GATE-or-kill decision (T3). Note the model returned 0 findings on a benign
2-line comment — precision/recall still unmeasured; only plumbing is proven.
