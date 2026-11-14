# ERNIE 5.5 Flash Preview — viability as an ODD worker

**Date:** 2026-11-14
**Status:** Measured, decision pending
**Scope:** `baidu/ernie-5.5-flash-preview:free` via OpenRouter, evaluated as a candidate
`gentle-ai-worker` (the ODD executor role) behind the `muse-spark-1.3-contributor`
orchestrator.
**Method:** live API probes against the operator's own key, plus published benchmark
aggregators. Every claim below is either measured locally or attributed to a named source.

## Verdict

**Capable executor, wrong worker for this repo — for one blocking reason, not a capability one.**

ERNIE is genuinely strong at agentic execution. It is the best of the free candidates on the
benchmarks that predict tool-loop work, and it is fast. But this repository's own
`docs/conventions/paid-model-policy.md` records that **Baidu fails the ZDR guarantee and was
rejected on exactly that ground**. That policy is about *paid* inference; ERNIE here is the free
tier, which is a different contract. The question is therefore not "is ERNIE good enough" but
"is a non-ZDR free endpoint acceptable for code that transits this repo", and that is a privacy
decision the operator has to make explicitly — not one to settle by benchmark.

Recommendation: **do not wire ERNIE as the ODD worker yet.** Use it first as a
**read-only explorer/research worker** (`gentle-ai-explore`), where the prompt is public
documentation and repo *structure* rather than repo *content*. If that proves out, revisit the
worker role with the privacy decision made deliberately.

## What ERNIE 5.5 Flash Preview is

- Baidu released **ERNIE 5.5 Flash Base** on 2026-11-05: open pre-training weights, no
  instruction tuning, for teams to fine-tune.
- The OpenRouter `:preview` checkpoint is the instruction-tuned build dated 2026-11-11.
- 280B total parameters, MoE. 128K context in pre-training, **1M for fine-tuning/inference**.
- The model is ~9 days old at the time of writing. Treat every number as provisional.

### Why "preview"

Because it is a pre-GA checkpoint. The base model landed on 11-05; the tuned preview on 11-11.
"Preview" here means *the weights are still moving*, not *a limited feature set*. Expect the
`:preview` alias to be repointed or retired without notice, and expect the model id to change
when GA ships — which matters because this repo pins models by exact id.

## Benchmarks

Favouring ERNIE (agentic / tool use — the relevant lane):

| Benchmark | ERNIE 5.5 Flash Preview | Best comparison |
| --- | --- | --- |
| Terminal-Bench 4.0 | **46.5%** | DeepSeek V4.1 Flash 42.3, GLM-5.3 41.8 |
| DeepSWE v1.1 | 71.2% | DeepSeek V4.1 Flash 77.0 |
| NL2Repo | 64.8% | Qwen3.6 Plus 37.9 |
| MCP Atlas | 84.6% | — |
| APEX-Agents | 64.2% | — |
| BrowseComp | 87.4% | — |

Against ERNIE (general intelligence — the lane a worker does *not* need):

| Benchmark | ERNIE | Reference |
| --- | --- | --- |
| Terminal-Bench-Science | 21.0% | Claude Opus 5.5 63.3% |
| AA-Omniscience | 25.2% | Claude Opus 5.5 62.0% |
| ProgramBench | 29.5% | Claude Opus 5.5 65.0% |

Aggregated capability indices (llm-stats.com, conservative TrueSkill, higher is better):

| Index | ERNIE | DeepSeek V4.1 Flash |
| --- | --- | --- |
| Reasoning | **50.7** (#12) | 46.9 (#32) |
| Agents | **38.5** (#11) | 36.6 (#21) |
| Coding | 37.9 (#20) | **38.6** (#16) |
| Tool use | 32.2 (#8) | 31.8 (#10) |

The shape is unambiguous: ERNIE wins on agentic and tool-use, loses narrowly on coding, and
collapses on general knowledge. That is a favourable profile for *executing* a plan. It is a
poor profile for *deciding* one — which is the orchestrator's job, and why it stays there.

## Measured locally (this key, this account)

### Capability probe — `merge_intervals` in Python

| Run | Model | Wall | finish_reason | out tokens | reasoning tokens | content chars |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | ERNIE | 1.9s | stop | 146 | 34 | 427 |
| 2 | ERNIE | 2.3s | stop | 402 | 297 | 393 |
| 3 | ERNIE | 1.4s | stop | 110 | 17 | 356 |
| 1 | Flint 40B | 3.3s | stop | 476 | 443 | 366 |
| 2 | Flint 40B | 3.4s | stop | 559 | 533 | 336 |

Both produce correct, well-formed code. ERNIE is roughly **2x faster** on this task and spends
far fewer tokens on reasoning.

### The failure mode that matters — reasoning starves the answer

This is the single most important operational finding, and it is a trap:

| Configuration | finish_reason | out tokens | reasoning | content |
| --- | --- | --- | --- | --- |
| `max_tokens=1200` | **length** | 1200 | **1201** | **empty** |
| `max_tokens=4000` | stop | 2916 | 1833 | 3846 chars, correct |
| `reasoning.effort=low` | **length** | 4000 | **4001** | **empty** |
| `reasoning.enabled=false` | (rejected) | — | — | — |

At `max_tokens=1200` ERNIE spent its entire output budget on reasoning tokens and emitted
**nothing**. No error, no warning — `finish_reason: length` with an empty `content` string.
`effort=low` made it worse, not better: it burned 4001 reasoning tokens and still produced no
answer.

**This is why `maxTokens` must be high, not merely adequate.** Reasoning and the answer share
the same `max_tokens` budget on this endpoint (pi documents this as
`thinkingTokenBudgetField`; it is not set on the generated catalog). Any worker config that
leaves the default 16384 or lower will intermittently return empty results, and the failure
presents as the model "not answering" rather than as a configuration error.

### Ceiling probe — how high can `maxTokens` go

| `max_tokens` | Result |
| --- | --- |
| 32768 | accepted, `finish=stop` |
| 65536 | accepted, `finish=stop` |
| 200000 | accepted, `finish=stop` |
| **921600** | **accepted, `finish=stop`** |

`921600` is the model's declared `top_provider.max_completion_tokens` and the API accepts it.
The current `models.json` entry already carries `maxTokens: 921600`, so the ceiling is in place
— but see the profile limitation below: the worker role cannot currently set it.

### Rate limiting — the free-tier caps did not bite

A 24-request burst against the free endpoint returned **24/24 HTTP 200**. No 429 observed.
Published caps remain 20 req/min and 50/day (rising to 1000/day after $10 of lifetime credit);
this account reports `is_free_tier: false` with `free_model_daily_requests` 131/1000 used.
A 24-request burst is not proof the 20/min cap is unenforced — it may simply be a soft or
per-model limit — but it did not trigger on this run.

### Privacy — `data_collection: deny` is accepted

The current `models.json` entry declares:

```json
"openRouterRouting": { "allow_fallbacks": false, "data_collection": "deny" }
```

A request with `provider.data_collection: "deny"` returned HTTP 200. OpenRouter accepts the
routing preference. That is **not** the same as a ZDR guarantee: `data_collection: deny` stops
training on the traffic; it does not promise retention limits. The repo policy distinguishes
these two explicitly.

## Blocking issue: ZDR and the repo's own policy

`docs/conventions/paid-model-policy.md` (sysadmin, canonical) states the rule and its origin:

> A paid provider must honour **both**:
> - `data_collection: "deny"` — it does not train on the traffic.
> - `zdr: true` — it retains nothing.
>
> These are **different guarantees**, and `zdr: true` is verifiable by effect: a provider that
> cannot honour it fails with `404 No endpoints found matching your data policy (Zero data
> retention)`. A provider that fails either is ineligible regardless of price. **Baidu passes
> the first and fails the second; it was rejected on exactly this ground.**

Two things to be precise about:

1. That policy governs **paid** inference. ERNIE here is the free tier — a different contract,
   and the policy does not directly bind it.
2. A probe with `zdr: true` returned HTTP 200, not the documented 404. That does **not** prove
   ZDR is honoured: OpenRouter silently drops unsupported routing preferences rather than
   erroring, which is the same behaviour documented for image inputs. **A 200 here is not
   evidence of retention guarantees.**

So the honest statement is: the free tier carries no ZDR claim, and the repo has already
rejected Baidu once on ZDR grounds for paid traffic. Sending repository code through ERNIE is a
privacy decision with a documented negative precedent, and it needs an explicit operator call.

## Comparison against the real alternatives

| | ERNIE 5.5 Flash (free) | Flint 40B (free) | DeepSeek V4.1 Flash 1017 (opencode-go, paid) |
| --- | --- | --- | --- |
| Price (in/out per M) | $0 / $0 | $0 / $0 | $0.15 / $0.60 |
| Context | 1.0M | 262K | 1.0M |
| Max completion | 921600 | 65536 | 393216 |
| Coding index | 37.9 | — | **38.6** |
| Agents index | **38.5** | — | 36.6 |
| Tool use index | **32.2** | — | 31.8 |
| Terminal-Bench 4.0 | **46.5%** | — | 42.3% |
| DeepSWE v1.1 | 71.2% | — | **77.0%** |
| Reasoning | open | open | open |
| Measured latency | **1.4–2.3s** | 3.3–3.4s | not measured |

Flint is a 40B MoE with ~2.5B active parameters, explicitly described by its publisher as
"for local coding agents". It is the wrong tool for orchestrating a repository — too small to
hold a multi-file plan. It is a reasonable choice for narrow mechanical edits.

DeepSeek V4.1 Flash is the current `gentle-ai-worker` and is the strongest of the three on
software-engineering benchmarks (DeepSWE 77.0 vs ERNIE 71.2). It costs $0.15/$0.60 per M, which
at this repo's measured cache-hit rate is small.

## Why the proposed role split is not currently expressible

The proposal was: `muse-spark-1.3-contributor` rationalises, ERNIE executes. The split itself is
sound — ERNIE's benchmark shape (agentic high, general knowledge low) fits an executor, and the
orchestrator is where general reasoning matters.

But there is a concrete configuration blocker. `profiles.json` entries accept exactly two keys:

```
claves usadas en perfiles: {'thinking', 'model'}
```

No `maxTokens`. The 921600 ceiling lives in `models.json` on the provider entry, so it applies
to any use of that model id — which means the ceiling *is* reachable. But there is no way to set
a **per-role** token budget, so a worker profile cannot independently lower or raise it. That is
fine for the "as high as possible" goal, and it is the reason no extra config is needed for it.

## Recommendation

1. **Orchestrator stays `muse-spark-1.3-contributor`.** ERNIE's general-knowledge collapse
   (Terminal-Bench-Science 21.0% vs Opus 63.3%) makes it a poor planner.
2. **Do not assign ERNIE as `gentle-ai-worker` yet.** The ZDR precedent is a real blocker and a
   privacy call, not a benchmark call.
3. **If ERNIE is adopted at all, start with `gentle-ai-explore`.** That role reads public
   documentation and repo structure; it is the lowest-exposure position and the one where
   ERNIE's agentic profile helps most.
4. **`maxTokens: 921600` is already set** on the provider entry and the API accepts it. No
   change needed. The operational rule is: **never lower it**, because the reasoning-starves-answer
   failure is silent.
5. **Pin the exact id.** `:preview` implies movement. Expect to re-pin when GA ships.

## Sources

- Baidu ERNIE 5.5 Flash Base announcement (2026-11-05), via Unite.AI and llm-stats.com
- benchlm.ai — ERNIE 5.5 Flash Preview benchmark ledger
- llm-stats.com — ERNIE 5.5 Flash Preview vs DeepSeek V4.1 Flash vs SWE-2 (indices)
- gptunnel.ru — cross-model table incl. Terminal-Bench 4.0, DeepSWE v1.1, ProgramBench
- openrouter.ai — model page and pricing for `baidu/ernie-5.5-flash-preview:free`
- apidog.com — OpenRouter free-tier rate limits (20/min, 50 or 1000/day)
- truefoundry.com — OpenRouter rate-limit mechanics
- bito.ai — DeepSeek V4.1 Flash 1017 agentic coding evaluation
- Local: all probes in this document, run 2026-11-14 against the operator's key