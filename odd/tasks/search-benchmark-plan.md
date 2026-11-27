# search-benchmark-plan — can the local stack really replace a paid search API?

Status: **Ready for execution — DO NOT START IN THIS SESSION.** Handoff document
for a fresh session. Lane: `docs/search-benchmark-plan` (branch created, tracker
is its only content). Commits as `docs:` (pilot-type work, label `type:docs`).

## Evaluation question (the thing the plan must answer)

Given a fixed set of real agentic coding queries, **what fraction of Exa's / Brave's
/ Tavily's / Jina's functional value does the local SearXNG + CRW stack deliver**
— measured as (a) content parity, (b) answer quality, (c) answerability, (d) p50/p95
latency, (e) quota/cost avoided — and **does the agent actually use it** when given
the chance?

Kill criteria: if the paired live benchmark shows local answer quality below an
agreed threshold on the operator's own query set, the README claim is downgraded
from "drop-in replacement" to "measurement + fallback layer" — with data, not
rhetoric.

## Why this is needed (evidence from this session)

- We measured **form parity** (4-5 results × 4000 chars markdown in 1.1-1.9s,
  one call) but **not quality**: Exa benchmark is n=1, no relevance judge.
- `provider-choice.jsonl` recorded 15 paid / 0 local / 5 errored → **0% local
  share**, but says nothing about whether local would have served those queries.
- `agent-fetch-report.sh` reports share, not success rate, latency by provider,
  or calls avoided. The "what % am I paying for?" question is **currently
  unanswerable** with the shipped observability.
- `chrysopoeia` README already says "honest limitations & ROI", but the numbers
  are explicitly labelled as not measured. This plan closes that gap.

## Research findings (scout evidence, 2026-11-20)

### Benchmarks that fit
| Source | What it measures | Fit |
|---|---|---|
| [perplexityai/search_evals](https://github.com/perplexityai/search_evals) | Provider harnesses, pinned datasets, graders, resumable traces, agent+grader cost split | **Closest protocol** — adapt with a SearXNG/CRW harness |
| [BrowseComp](https://github.com/openai/simple-evals/blob/main/browsecomp_eval.py) | 1,266 hard browsing questions, accuracy via persistent browsing | Strong fit; costly (paid) |
| [DeepSearchQA](https://huggingface.co/datasets/google/deepsearchqa) | 900 multi-step fact-collation prompts, Apache-2.0 | Strong fit; many tool calls |
| [FreshStack](https://fresh-stack.github.io/) | Recent technical-doc retrieval with nugget judgments | Best offline proxy for docs freshness |
| [FreshQA](https://github.com/freshllms/freshqa) | Time-sensitive QA with refresh cadence | Good live/cached fit; answers drift |
| [Inspect AI](https://inspect.aisi.org.uk/) | Dataset→solver→scorer, web/bash/MCP tools, Docker sandbox | Best local task runner |
| [promptfoo](https://www.promptfoo.dev/docs/intro/) | Local CLI, caching, concurrency, model graders | Practical for pairwise ranking + CI |

### Gentle Shell's own measurement doctrine (mirror this, don't copy blindly)
- `gentle-pi/docs/render-cache-performance.md:7-46` — paired AB/BA worktrees,
  medians + exploratory p95, CPU/memory, cold/warm equivalence.
- `gentle-pi/docs/readme-reference.md:699-710` — STATUS timing broken into stages
  (host/dispatch/resolution/adapter/decode/total) with "overlapping, not additive".
- `gentle-pi/docs/prompt-budget.md:11-28` — UTF-8 bytes vs ceilings; explicit note
  that bytes ≠ tokens and imply no latency saving.
- `gentle-pi/README.md:147-158` — proportional routing: wall-clock, turns,
  API-equivalent cost, hidden acceptance suites, **explicitly n=1**.
- `gentle-pi/docs/review-coordinator.md:39` — benchmark data is NOT shipped in
  the npm package (reproducibility caveat).

### Do NOT copy
BEIR/MS MARCO/TREC/NQ leaderboards (static qrels, no freshness/agent loop),
MTEB/vector-DB/ANN benchmarks (index recall ≠ source coverage), SWE-bench without
a search intervention (confounds coding ability), Gentle Shell TUI microbenchmarks
(different axis), generic knowledge MCQs (reward memorization over "don't know").

## Specs

- **S1 (query set)**: freeze 30-50 paired coding queries in `benchmarks/queries.jsonl`,
  in 5 classes: `error`, `freshness`, `longtail`, `bulk`, `locale`. Each with
  class, expected-answer shape, and a pinned date. Operator-authored; no synthetic
  queries. Never contains credentials.
- **S2 (runner)**: `benchmarks/run_paired.sh` runs the SAME prompt per query with
  only the provider swapped: local (`fetch.sh search --content`) vs paid
  (`web_search` Exa, plus Brave/Tavily/Jina if keys exist). Records top-k URLs,
  answer, tool-call count, p50/p95 latency, errors, 429s, per-call cost. Resumable
  traces; cache snapshots; log web drift. Follow `search_evals` trace/cost shape.
- **S3 (judge)**: blind randomized A/B scoring with `model_graded_qa` (Inspect) or
  promptfoo model grader: answer correctness 1-5, source authority 1-5, freshness
  1-5, actionability 1-5, plus `answerable | abstain`. Record judge model + cost
  separately. Human spot-check of 10% of pairs.
- **S4 (outcome observability)**: new `search-outcome.jsonl` sink in the extension,
  same producer-agnostic schema as `degradation.jsonl`:
  `{ts, query_hash, provider, class, latency_ms, retried_with, results, with_content}`.
  `query_hash` one-way sha256 only — no query text. `retried_with` is the key
  signal: `fetch_local` followed by `web_search` with the same hash in <60s means
  local did not serve. Declare `class` as an optional field on `fetch_local`.
- **S5 (report)**: extend `agent-fetch-report.sh` with success rate (no retry),
  local vs paid p50/p95, estimated paid calls avoided, and cost/query. Verdict:
  "you are paying for the X% of queries local does not resolve" — with the
  n and the judge caveat printed alongside. Weekly ntfy aggregate only (Tier 3,
  never per event, needs operator grant).
- **S6 (docs)**: update `chrysopoeia` README with the measured % and the dataset
  link; update homelab `docs/research/agentic-fetch-resilience.md` final verdict
  replacing "not measured" with the numbers; add a TIL on paired-search benchmark
  methodology. **Vendor the benchmark harness into chrysopoeia** (not a link that
  rots): `benchmarks/` copied from the lane with provenance in a `SOURCES.md`.

## Tasks

- **T1** (fresh session, parent): create lane `feat/search-benchmark-outcome` from
  `forgejo/main`; extend the extension + report (S4, S5) with tests. Measurement
  first — no benchmark runs yet. Commit as `docs:`/`feat:` per branch type.
- **T2** (parent or scout): author `benchmarks/queries.jsonl` (S1) with the
  operator present — the query set is a product decision, not an agent invention.
- **T3** (scout, read-only): reproduce the `search_evals` trace shape locally
  and choose Inspect AI vs promptfoo; report a 10-query dry-run cost estimate.
- **T4** (parent): build runner (S2) + judge (S3), execute the paired benchmark
  with the **budget the operator authorizes** (paid calls + judge tokens cost real
  money). Record n, date, provider versions, and every caveat.
- **T5** (parent): docs + vendor to chrysopoeia (S6) + PR in homelab + contents-API
  push to GitHub (RDD blocks `git push` outside the workspace — use `gh api`).
- **T6** (parent): post-merge verification, lane retire on `limpia`, Engram summary.

## Log

- L1 (usuario, verbatim): "Ok, entonces creemos esos benchmarks y tirar un
  multi-scouting o un solo scoutter en internet para buscar a Gentic Skills de
  Benchmarks. Anda el reto de Gentle Shell específicamente que aplicó muchísimos
  benchmarks en su proyecto sobre diferentes Measurements... según todo lo que
  mencionas hay un claro gap en el proyecto. Así que sigamos desarrollando, hacer
  el explore y crea el ODD y decime cuándo estoy listo para ejecutar, ya que
  preferiría hacerlo en otra sesión porque vos ya tenés mucho contexto para
  ejecutarlo."
- L2 (decision): single scout used (evidence budget + one focused question);
  plan is READY but explicitly NOT executed in this session per operator request.
- L3 (scope): benchmark measures substitution value, not "who has better
  ranking"; quality claims stay unmeasured until S3 produces a judge verdict.
