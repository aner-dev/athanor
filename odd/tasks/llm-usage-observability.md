# LLM usage observability — retire the false SSOT, wire the metrics plane

`docs/conventions/llm-usage-tracking.md` claims to be the source of truth for
model selection and spend, but the real SSOT moved to `~/sysadmin`, its price
table is stale, and its spend estimate is wrong by 3x. This feature demotes it
to a pointer + observability contract, then wires the homelab-side metrics
plane. Sibling feature (pin, policy, watchers): `~/sysadmin/odd/tasks/openrouter-harness.md`.

**Branch:** `feat/llm-usage-observability` · **Base:** `forgejo/main` @ `d96f66c9`
**TDD:** disabled for the docs tasks; T3/T4 need a live cluster and are gated on
the ADR-071 decision below.

## Specs

- **S1.** `docs/conventions/llm-usage-tracking.md` must stop claiming SSOT
  authority. It becomes an index: what exists, where the authority lives, and
  the observability contract.
  User, verbatim: *"no sigas estandares sin cuestionarlos, llm-usage-tracking, y
  demas, si hay que cambiarlos y refactorizarlos para y por este nuevo openrouter
  ODD, se hace sin problema. Los estandares no son reglas inmutables, son objetos
  vivos que se van refinando."*
- **S2.** The pricing table is removed from the doc. Prices rotate — measured
  drift: OpenInference completion went `$0.08 → $0.12/M` in roughly two weeks.
  No price sheet is committed to this repo.
- **S3.** The spend estimate is corrected. The doc claims `≈ $0.22/day`; the
  OpenRouter activity API shows `$0.64–0.70/day` (2026-10-18/19). The error came
  from assuming `cacheRead` was free.
- **S4.** The doc points to the canonical homes: `~/sysadmin/docs/conventions/paid-model-policy.md`
  (paid allowlist + ceiling + fail-closed rule), `~/sysadmin/docs/guides/pi-openrouter-pin.md`
  (the pin and how to verify it), `~/sysadmin/configs/` (config SSOT). It must not
  restate their content.
- **S5.** The doc records the verified workload facts that make provider choice
  non-obvious, so no future reader repeats the Baidu mistake: **cache-hit
  92.6%**, prompt:output ≈ **19:1**, and cache-read price as the dominant term of
  the *input* half. Verified source: OpenCode SQLite `~/.local/share/llm-usage/usage.db`
  plus `openrouter activity`.
- **S6.** The `~/bin/*` tooling (`llm-usage`, `sync-*-usage.sh`, the cron entry,
  the SQLite schema) is described as an **external dependency with a named
  owner**, not as repo content. The doc must say plainly that those paths live
  outside this repo and are not versioned here.
- **S7.** (gated) LLM usage metrics reach VictoriaMetrics, with a Grafana
  dashboard in `apps/observability/grafana`.
- **S8.** (gated) A `VMRule` alerts on the conditions that matter: daily spend
  over threshold, `:free` daily-quota exhaustion, and paid-model usage appearing
  when the policy says it should not.

## Tasks

| ID | Spec | Route | Commit |
|----|------|-------|--------|
| T1 | S1–S6 | inline — single docs file | |
| T2 | S4 | inline — cross-link rows in `docs/guides/README.md` if needed | |
| T3 | S7 | **delegated** — cluster observability work; needs `apps/observability` + VMA knowledge | |
| T4 | S8 | **delegated, BLOCKED** — see below | |

**T4 is blocked on ADR-071**, which is still `Proposed` and records that the
alerting path contradicts ADR-029 (in-cluster ntfy runs `deny-all` with
unauthenticated webhooks). Adding an alert route before that resolves would
build on a known-broken path. T4 stays pending until ADR-071 is accepted or the
route is decided; do not invent one.

T3 is the only task that needs delegation: it touches an area this investigation
did not map. T1/T2 are a single docs file and stay inline.

## Log

- **L1 (user, verbatim):** "uso openrouter como mi main y hasta ahora unico
  provider de API keys de LLMs. La UI es buena para temas de metricas, usage, y
  demas. Pero aun asi, creo que diseñar una integracion profunda en el homelab y
  CLI-agentic focused sería una buena idea. Por ejemplo, estuve usando deepseek
  v4.1 flash y andaba lento, hice un analisis y me di cuenta que estaba usando un
  provider de openrouter CARO Y LENTO; cambie a inference-net y ahora deepseek
  VUELA y es mas barato! todo eso se puede repetir en el futuro con demas api
  keys, o con las free tiers de openrouter api key (minimax free tier lo uso
  muchisimo e.g.). tambien tengo una 'openoruter API key management', nose si
  puede servir para esto. Y es poco probable que use otro modelo PAGO despues de
  deepseek-v4.1-flash, ya que es el mas barato y ROI para usar. Sin embargo, un
  ODD de 'openrouter cli-agentic harness' creo que podría ser una buena idea.
  Tengo 'openrouter-cli' & 'openrouter-inspector' CLI tools instalados. Con este
  contexto, hace un explore read-only + thorough analysis de la posible
  integration y plan ODD, me gustaria analizar una implementacion tal."

- **L2 (user, verbatim):** "pero para, estoy en openrouter UI y el output tokens
  de deepseek aparece como 0.12$, NO el 0.72 que me acabas de mostrar. Estoy
  pagando casi 7 veces mas por usar inference-net? [...] Y ese es
  'openinference', es otro provider?"

- **L3 (user, verbatim):** "no sigas estandares sin cuestionarlos,
  llm-usage-tracking, y demas, si hay que cambiarlos y refactorizarlos para y por
  este nuevo openrouter ODD, se hace sin problema. Los estandares no son reglas
  inmutables, son objetos vivos que se van refinando."

- **L4 (evidence, 2026-10-20):** the doc's four concrete falsehoods, each
  verified — (a) claims SSOT while the pin SSOT lives in `~/sysadmin/configs/`;
  (b) publishes `$0.04/M in, $0.144/M out` which matches neither the pinned
  provider (measured `$0.103/$0.720`) nor the current headline endpoint
  (`$0.0355/$0.12`); (c) `defaultModel` says `nvidia/nemotron-3-ultra-550b-a55b:free`
  while the live default is the pinned DeepSeek; (d) `≈ $0.22/day` vs measured
  `$0.64–0.70/day`.

- **L5 (evidence):** the doc's "Related Files" all live outside this repo
  (`~/bin/llm-usage`, `~/bin/sync-openrouter-usage.sh`,
  `~/.local/share/llm-usage/usage.db`). The homelab repo documents a system it
  does not own and cannot version — that is the structural reason the doc rotted.

- **L6 (decision):** the homelab share of the OpenRouter integration is the
  **observability plane only**. Watchers belong in `~/sysadmin` per
  `docs/conventions/watcher-scripts.md` (split trigger: three or more watchers, a
  shared library, or a secret-store the cluster repo must not see — this is all
  three).

## Applicable checks

- The doc renders and every cross-repo path it cites exists (`test -f`).
- No price literal remains: `rg '\$[0-9]+\.[0-9]+/M' docs/conventions/llm-usage-tracking.md`
  returns nothing.
- `rg -n 'llm-usage-tracking' docs/` finds every inbound reference and each one
  still resolves after the rewrite.
- T3/T4: cluster-side verification per `docs/guides/testing-and-validation.md`
  (L1–L4 locally; L6 needs a kubeconfig and never runs blind in CI).
