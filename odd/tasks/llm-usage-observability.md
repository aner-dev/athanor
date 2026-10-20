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
- **S9.** `AGENTS.md` (`### Other References`) carries **pointer lines** to the
  host-level SSOT in `~/sysadmin` — the provider-economics guide, the pin guide,
  the harness spec, and `configs/` — plus the single-home rule for the inference
  key. Pointers only: no content is copied into this repo. This is the fix for
  the discoverability problem that motivated the (rejected) proposal to mirror
  the docs here.

## Tasks

| ID | Spec | Route | Commit | State |
|----|------|-------|--------|-------|
| T1 | S1–S6 | inline — single docs file | `673950bd` | done |
| T2 | S4, S9 | inline — `AGENTS.md` pointer lines | `20947309`, `88aee8bc` | done |
| T3 | S7 | delegated → **fell back to inline** (L11) | `970dc1bf` (contract), `cc9956ff` (dashboard) | done, declaratively; live L6 pending the merge |
| T4 | S8 | delegated → **fell back to inline** (L11) | `b020d6a3` | done, declaratively; live L6 pending the merge |

**T4 is unblocked.** The task text said T4 waits on ADR-071, which was still
`Proposed` when the document was drafted. ADR-071 is **Accepted (Option A,
2026-10-16)** — the same fact recorded in L8 — so the alert route may be
built. The rules follow the accepted path: `VMRule` objects evaluated by the
central `vmalert`, delivered through the in-cluster ntfy sink (ADR-029
carve-out).

**The metrics plane had to be repaired before any of this could be verified**
(L9, L10). That repair landed here as its own work unit (`6d2cca42`): it is a
two-file fix to a downed tier-1 service, not a design change.

**Still outside this repository:** the host-side producer that turns
`usage.db` into the contract's metrics. It belongs to the sibling harness
track (`~/sysadmin/odd/tasks/openrouter-harness.md`); this repository
publishes the contract it must satisfy.

- **L9 (evidence — the metrics plane was down, 2026-10-20):** the target of
  S7/S8 was not running. `vmsingle athanor-metrics-db` was OOM-killed
  (exit 137) under `resources.limits.memory: 128Mi` and had been in
  CrashLoopBackOff for 10 days (1281 restarts): the vmagent remote-write was
  refused, the vmalert datasource and the Grafana datasource pointed at a
  dead endpoint, and every dashboard was empty. Separately, `vmalert`'s
  `remoteWrite.url` carried the `/api/v1/write` path, but VMAlert expects
  the BASE endpoint (the operator appends the path), so the live pod posted
  to `/api/v1/write/api/v1/write` and vmsingle answered "unsupported path
  requested" — every alert result was dropped even before the crash.
  `odd/tasks/fix-alerts-pipeline.md` (Finding 3) had already recorded the
  crashloop as another track's follow-up.
- **L10 (decision — repair here, 2026-10-20):** the user asked for the fix to
  be done here if its complexity and code demand were not great. Analysis:
  the repair is two files and ~10 lines — a resource size read from
  `docs/conventions/hardware-limits.md` and a one-line URL correction — so a
  separate worktree, PR and merge cycle would cost more than the change. It
  landed as its own work unit (`6d2cca42`), separately committable and
  cherry-pickable if the reviewer wants it on its own branch. The
  **duplicate self-scraping** defect it exposed (vmsingle and vmagent scrape
  the same targets; the database's copy carries no external labels) was
  parked as its own track instead: it changes what data exists cluster-wide
  and belongs to the model ADR-016 and ADR-060 own
  (`odd/tasks/victoriametrics-self-scrape-dedup.md`).
- **L11 (evidence — the writer delegation was unavailable, 2026-10-20):** T3
  and T4 are marked "delegated" in this document, and both were dispatched to
  `gentle-ai-worker`; all four launches failed at turn 0 with
  "assistant reported an error". Cause: the worker profile resolves to
  `ollama/rafw007/ornith-claude-coder`, and the `ollama` provider does not
  exist in `~/.gentle-shell/agent/models.json` (providers: `llama-cpp`,
  `openrouter`, `zai-free`, `openrouter-inference-net`). Starting the local
  ollama daemon was not enough — the provider entry is missing. The only
  other writing-capable agent (`jd-fix-agent`) refuses work that is not a
  judgment-day correction, by its own activation contract. Both writer tasks
  were therefore executed inline by the parent, and the delegation gap is
  reported rather than hidden. Fixing the worker profile belongs to the
  host-level config SSOT (`~/sysadmin/configs`), not to this repository.
- **L12 (evidence — the transport works, 2026-10-20):** with the plane
  repaired (live patch, see L13) a sample was pushed from the HOST to
  `vmsingle` and read back: `POST .../api/v1/import` with one VictoriaMetrics
  JSON line returns 204 and the series is queryable (`/api/v1/query_range`
  and `/api/v1/export` show
  `llm_usage_contract_probe{source="openrouter-api",stage="contract-test"}`).
  Prometheus remote write on the same host was **not** proven: a hand-rolled
  protobuf+snappy payload was rejected ("cannot decompress snappy-encoded
  request"), so the contract now names the JSON-line import endpoint as the
  verified transport and keeps remote write as the alternative `vmagent`
  uses. A probe series named `llm_usage_contract_probe` now exists in the
  TSDB; it is not part of the contract and the dashboard ignores it.
- **L13 (state — live drift, 2026-10-20):** the repair was applied to the
  LIVE cluster with `kubectl patch` (not declaratively) to verify it:
  `vmsingle` came up `2/2 Running` with 0 restarts and the TSDB serves
  9671 series across 23 jobs; `vmagent` writes without "connection
  refused"; `vmalert`'s double-path error is gone. Flux reconciles `main`,
  so until this branch is merged the live CRs are drift from the declared
  state and Flux may revert them. Reverting the live patch re-breaks the
  plane (128Mi → OOM), so the patch is left in place and disclosed.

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

- **L7 (decision — SSOT placement, 2026-10-20):** the user proposed making this
  repo the SSOT and mirroring into `~/sysadmin`, on the grounds that homelab
  carries ~80% of development throughput. **Rejected.** SSOT placement follows
  what the artifact governs and who can apply it, not where the typing happens.
  The harness governs `$HOME` state (`~/.gentle-shell/agent/*.json`,
  `~/.pi/agent/*.json`) and its key is a host credential with no cluster
  consumer; sysadmin already owns the `$HOME` mirroring tooling. Reversing it
  would either make sysadmin depend on a homelab checkout or make homelab write
  `$HOME`, violating its "stay inside this repo" boundary. The empirical
  argument is in this repo: `docs/conventions/llm-usage-tracking.md` already
  tried to be the SSOT from inside homelab, and it rotted (spend under-reported
  3x, wrong default model, prices matching no real endpoint). The user's real
  problem — the docs being far away while working here — is solved by S9's
  pointers, which cannot rot.

- **L8 (evidence — OpenBao and ADR-071):** the inference key does **not** get a
  second home in OpenBao. ADR-009 (sysadmin, Accepted) fixes one home (Pi's
  `auth.json`, resolved by `!command`) so a leak has a single remediation and no
  copy to purge. OpenBao is the *cluster's* secret SSOT (ADR-078); the alerting
  plane is a SOPS carve-out (ADR-029 + ADR-071 Option A, **accepted 2026-10-16**,
  `feat/ntfy` T1 — no user decision outstanding). ADR-071's body still carries
  pre-acceptance text that makes it read as pending; noted for a separate docs
  fix.

## Applicable checks

- The doc renders and every cross-repo path it cites exists (`test -f`).
  **Done, with one caveat:** three of the cited sysadmin documents
  (`paid-model-policy.md`, `openrouter-provider-economics.md`,
  `openrouter-harness.md`) are published on the sysadmin branch
  `feat/openrouter-harness` (worktree `~/sysadmin.feat-openrouter-harness`),
  not yet in sysadmin `main`. The doc says so instead of pretending.
- No price literal remains: `rg '\$[0-9]+\.[0-9]+/M' docs/conventions/llm-usage-tracking.md`
  returns nothing. **Done (no match).**
- `rg -n 'llm-usage-tracking' docs/` finds every inbound reference and each one
  still resolves after the rewrite. **Done:** the only inbound reference is
  `AGENTS.md`, and it resolves.
- T3/T4: cluster-side verification per `docs/guides/testing-and-validation.md`
  (L1–L4 locally; L6 needs a kubeconfig and never runs blind in CI).
  **L1–L4 done** (yamllint signal, `kustomize build`, `kubeconform` — no new
  failures beyond the known pre-existing ones: the SOPS-encrypted
  `ntfy-auth` / `ntfy-webhook-auth` secrets, the `linkding` CNPG
  `retentionPolicy` field and the `agent-observer` ClusterRole).
  **L6 partially done** for the metrics plane repair (L13); the dashboard and
  the rules need this branch on `main` to be reconciled (Flux tracks `main`).
