# PR Review Functionality Audit — 2026-11-26

Scope: read-only functionality audit for AI-assisted code/PR review in the homelab. Docs-only: no manifests, no cluster access, no secret reads, no commits. Capability statements come from primary sources (repo files below + upstream repos/docs fetched via direct primary-source fetch and Exa snapshots) — not marketing pages. Version-dependent claims are marked "verify against deployed version". No secret material in this report (names only).

## Exact trigger strings (verbatim, unedited)

T1 (2026-11-26): "alibaba's PR reviewer is the open-sourced of coderabbit? alibaba/open-code-review hay una cierta infrastructure ya desplegada sobre cybersecurity en el home lab y en la linux host prowler clip operator and tree y quizás cube escape o alguna otra regla pero code rabbit como era algo pavo lo había descartado al menos temporalmente nevertheless este nuevo proyecto ali va tuvo récord de estrellas en github y es básicamente el code rabbit open sourceado así que hacer deep research y análisis sobre el rey de integrarlo en el home lab lo que obviamente no es una instalación y ya está es una integración significantemente gruesa y demandante la llamaría que tiene que ser bien planeada críticamente."

T2 (2026-11-26): "2: gga / gentleman guardian angel integraron el principio de los primeros días de uso de Gentle Shell y había tenido un iso con un no me acuerdo que feature y no le integré más pero parece un open source project bastante bueno nevertheless parecía ser un open source replacement para Code Gravit pero no estoy seguro de eso entonces analizar su integración con respecto al proyecto de Aliva va lo reemplaza completamente o lo hace cubre gentleman guardian angel un gap funcional que no cubriríamos con ningún otro engine etc todas esas preguntas tiene que responder la research y su posterior documentación"

T3 (2026-11-26): "Sí, escribilo. Y según toda esta deep research, ¿podés dar un veredicto final de si vale la pena hacer una integración deeply sobre este proyecto que viene explotando en GitHub y la community en el Home Lab en un ODD más pensado, crítico, analítico y extenso? Ya que creo que tenemos que seguir indagando en esto de integrarlo. Y bueno, también hace la documentation markdown file writing de el análisis de Gentleman Guardian Angel y toda la research que hiciste ahora mismo curada."

Interpretation note: "rey" in T1 is read as ROI. "Code Gravit", "clip operator and tree", "cube escape" are treated as uncertain names and resolved against repo evidence below — no match found for Prowler/Kyverno/CodeRabbit/CodeGravit as deployed components.

## Short answer

`alibaba/open-code-review` (`ocr`) **is the closest thing to an open-source CodeRabbit, but it is not CodeRabbit open-sourced** — different vendor, different architecture, different hosting model. CodeRabbit is proprietary SaaS with no Forgejo host; `ocr` is Apache-2.0 Go CLI with a deterministic pipeline plus per-bundle LLM agents, and Forgejo support exists only via third-party glue.

`gentleman-guardian-angel` (GGA) **does not compete with `ocr` and does not replace it**. GGA is a local pre-commit hook enforcing `AGENTS.md` before the commit leaves the machine. `ocr` is a CI-side PR reviewer posting line-level comments. They cover disjoint gaps. There is no "Code Gravit" product to replace — that name resolves to nothing in this repo or upstream.

The honest integration answer is two-track and conditional: **revive GGA now (cheap, zero runner cost), pilot `ocr` as SIGNAL on a narrow path filter (expensive, must prove itself)**. A full deep integration of `ocr` as GATE, webhook service, or cluster workload is not justified today — runner capacity, third-party glue ownership, model quality on IaC diffs, and the data-leaving-cluster decision are all unresolved.

Verdict legend: **Covered locally** = existing tool already supplies it; **Client-side gap** = real friction fixable without a server; **Conditional** = value only with a proven trigger; **Not a goal** = deliberately owned elsewhere; **Not shipped** = upstream does not provide it.

## Current homelab baseline (names only, no values)

- Scanners pinned: **trivy, kubescape** (`mise.toml:79-80`). No Prowler, no kube-bench, no Kyverno matches repo-wide. Only Kyverno reference is prose checklist (`.agents/skills/gitops-repo-audit/references/security-audit.md:43`), not deployed.
- CI signal plane: ~15 jobs in `.forgejo/workflows/pr-gate.yaml:64-1050` (branch-name, skill-parity, base-integrity, render, values-subset, adr-lint, diagrams-drift SIGNAL, lint-signal, capacity-signal, kernel-range-signal, trivy-config-signal, media-signal, rule-contract, scrape-contract, toolchain-falsification, til-index, doc-links, cluster-target-signal). **Zero AI-review job.** `trivy-config-signal` runs `scripts/check-trivy-config.sh` against `tests/security/trivy-config-accepted.yaml` (`scripts/check-trivy-config.sh:24`, `pr-gate.yaml:673-728`). Image scan + SBOM trial in `src-build-verify.yaml:282-310`.
- Only bot: **Renovate** (`apps/kustomization.yaml:57`, `contracts/contract.yaml:884-899` ESO `renovate-secrets`, non-admin `renovate-bot`, `read/write:repository + read/write:issue`, 90d rotation, `scripts/host-mint.manifest:29-34`).
- Policy plane: Cilium CCNP zero-trust baseline + host baseline firewall + per-app `cnp.yaml` (rustfs, linkding, routing, renovate, ntfy, grafana, romm, navidrome, jellyfin). No AI policy component.
- GGA state: `.gga:1-59` exists with `PROVIDER="opencode"`, `FILE_PATTERNS="*.yaml,*.yml,*.tpl,*.tf,*.toml,*.md"`, `RULES_FILE="AGENTS.md"`, `STRICT_MODE="false"`, `OPENCODE_VARIANT="minimal"`, `TIMEOUT="300"`. Comments are homelab-specific (human-written). But: no git hook wired (`odd/refine-harness/handoff/t6-lanes.md:27` — no hooksPath, no `.githooks/`, no pre-commit), not in `mise.toml` tools, zero mentions in `docs/` or `odd/`. Configured but inert.
- Runner ceiling: one daemon, `capacity: 2`, podman socket, 300m/384Mi (`apps/forgejo-runner/README.md:3,69-71,145`, `apps/forgejo-runner/base/helm-release.yaml:222-237`). Raising to 3 waits on 48h metrics.
- Privacy doctrine: `docs/research/local-llm-privacy-threat-model.md:45` — no egress by default, OpenAI-compatible endpoint on LAN/tailnet, fixed `base_url`, tiering + no-cloud-fallback rule. Ready-made provider policy for any reviewer.
- Identity/exposure contract: `docs/conventions/identity-plane-coverage.md:89` (forgejo OIDC row; no bot/review-service row). New internal route would need CNP + HTTPRoute + identity row.
- Secret doctrine: SOPS + Teller + ESO via `contracts/contract.yaml` (ADR-088); LLM inference key has exactly one home — Pi `auth.json` (sysadmin ADR-009). A cluster-side LLM key copy is a new explicit decision.

## Capability inventory

### A. PR review depth (the CodeRabbit question)

| Capability | What it gives | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| A1. Line-level PR comments with diff positioning (`ocr` deterministic pipeline: file selection, semantic bundling, template rule matching, reflection) | Findings anchored to changed lines, per-bundle agent review, SARIF/JSON output, whole-repo `scan` mode | No Forgejo publication upstream — ships GitHub Actions, GitLab CI, Gerrit, GitFlic, Bitbucket, Codeup glue via `examples/*/post_review.py` only; Forgejo depends on community `ocr-forgejo` | Human review + ~15 CI signal jobs; no AI positioning at all | Conditional — real gap, but only closable via third-party glue |
| A2. Hosted review with learnings/chat (CodeRabbit) | Vendor-hosted context engine, chat, organization learnings | No Forgejo host (docs list GitHub, GitLab, Azure DevOps, Bitbucket only); self-host = Enterprise contract, $24-90/dev/mo; data leaves to vendor by design | Nothing — deliberately discarded as "pavo" per T1 | Not a goal — blocked on Forgejo support + SaaS cost + data residency |
| A3. Commit-time standards enforcement (GGA hook) | Blocks `FAILED` commits locally against `AGENTS.md` before push; host-agnostic, zero CI cost | No diff positioning, no SARIF, no retrieval/index, no PR comments; whole-file text vs rules only | Nothing wired — `.gga` inert, no hook, no doctrine | Client-side gap — fixable with hook + mise pin, no server |
| A4. IaC-aware config review (`ocr` rule templates + `scan`) | Template-matched checks over YAML/TF/TOML plus LLM judgment; claim of higher precision/F1 vs Claude Code at ~1/9 tokens on self-reported AACR-Bench (200 PRs/1,505 defects, README) | Self-reported bench only; one disputed independent datapoint (12% precision on 10 Martian-bench PRs, InfoQ Sep 2026); lower recall by vendor's own admission; no homelab-measured precision on Flux/Cilium diffs | `trivy-config-signal` (misconfig baseline), render/values/adr/rule-contract jobs | Conditional — precision on this repo's diffs is the unproven trigger |

### B. GGA deep dive (curated research)

GGA = `Gentleman-Programming/gentleman-guardian-angel`, MIT, pure Bash/Makefile, ~1,352 stars, created 2025-12-12, top contributor from the Gentleman Programming education brand, ~131 days stale at last tracker read. Providers: claude, gemini, codex, opencode, cursor, kilo, kiro, ollama, lmstudio, github, minimax. Reads staged files matching `FILE_PATTERNS`, sends `RULES_FILE` + contents to the provider CLI, blocks on FAILED. Also documents husky/lint-staged/CI usage — but its native form is a git hook, not a CI bot.

- Gives: cheapest possible enforcement of repo conventions at commit time; works with any CLI provider including `ollama:<model>`; no runner, no PAT, no API surface, no exposure row.
- Does NOT give: PR review, inline positioning, SARIF, repo-wide scan, learnings, Forgejo integration, or anything resembling a "CodeRabbit replacement". It is not a "CodeGravit replacement" either — no such product was found; `code-gravity.vercel.app` is an unrelated algorithm-practice site.
- Homelab fit: `.gga` is already authored for this repo (IaC-heavy patterns, `STRICT_MODE="false"` with documented rationale about agentic transcript overflow, `OPENCODE_VARIANT="minimal"` for token floor). Wiring = install hook + mise pin + one doctrine paragraph. Cost ≈ 0.
- Rot risk (proven here): configured-but-unwired rots silently — exactly what happened. Any GGA revival must include a heartbeat (e.g. a CI SIGNAL job that fails when the hook is absent, or a `mise run gga:check`), or it will rot again.

### C. Forgejo integration (where the "gruesa" lives)

| Capability | What it gives | What it explicitly does NOT give | Current alternative | Gap verdict |
|---|---|---|---|---|
| C1. Upstream Forgejo publisher | N/A | **Not shipped** — `ocr` upstream owns no Forgejo path | None | Not shipped |
| C2. Community `ocr-forgejo` glue (Evobug) | `PR opened → Forgejo Actions → ocr review --format json → Forgejo review API` (inline + summary), `/ocr` re-trigger, dedupe marker `<!-- open-code-review -->`, cost knobs `OCR_ROUTE_SEVERITY_BELOW`, `OCR_CONCURRENCY`, `OCR_LLM_MODEL`, internal API via `FORGEJO_API_URL=http://forgejo:3000/api/v1`, job image with git/node/bun | No upstream maintenance; bus-factor 1 on a personal Forgejo; Forgejo returns HTTP 200 for out-of-diff anchors and silently invalidates them (glue works around via `git diff -U3` line map; verified by glue author against Forgejo 16.0.2) | None | Conditional — adoptable only by vendoring the glue and owning the review-API surface |
| C3. Webhook-service form | Event-driven review without Actions polling | Would need a new app + CNP + route + identity-plane row + availability story; no such component exists in either project | Forgejo Actions as event source (no receiver needed for the Actions form) | Not a goal for the pilot — Actions form avoids a new service |
| C4. Per-repo cost | One workflow file per repo after the image + bot exist | Still needs the shared image rebuild + digest-repin ceremony (cf. `apps/forgejo-runner/Containerfile:16-17,65-67`, `docs/guides/ci-runner-images.md`) | `debian-slim` label pattern | Conditional on image lane |

### D. Model provider and privacy

| Capability | What it gives | What it explicitly does NOT give | Current alternative | Gap verdict |
|---|---|---|---|---|
| D1. Arbitrary OpenAI-compatible provider (`ocr` `custom_providers`, explicit Ollama recipe `http://127.0.0.1:11434/v1`, `protocol openai`) | LAN/tailnet gateway viable per `local-llm-privacy-threat-model.md:45`; no vendor lock | No guarantee of quality — model **must support native tool calling** (`qwen3:32b` cited working; thinking models "can never work"); a non-tool-calling local model fails the run outright | No reviewer LLM today | Conditional — provider exists in doctrine, capable model unproven here |
| D2. Built-in providers (anthropic, openai, openrouter, bedrock, gemini, dashscope, deepseek, xai) | One-flag switch to cloud models | Sends whole changed files (not just diffs) to the endpoint + findings to Forgejo API; telemetry OTLP off by default (would point at `otel-collector` if enabled); cloud path contradicts no-cloud-fallback unless explicitly decided | Pi `auth.json` single-home rule (sysadmin ADR-009) | Conditional — cloud = explicit data-leaving-cluster decision with record |
| D3. GGA provider flexibility (any CLI incl. `ollama:<model>`) | Local commit review with zero cluster data flow | Same model-quality question at smaller blast radius (advisory, local-only) | `PROVIDER="opencode"` in `.gga` today | Covered locally once wired — cheapest LLM proving ground |

### E. Bot identity, secrets, exposure

| Capability | What it gives | What it explicitly does NOT give | Current alternative | Gap verdict |
|---|---|---|---|---|
| E1. Non-admin bot PAT (`ocr-bot` mirroring `renovate-bot`: `read/write:repository + read:user`, 90d rotation) | Least-privilege review identity | No identity without contract payload + ESO row + `host-mint` ceiling entry + rotation ceremony + `identity-plane-coverage.md` touch | `renovate-bot` precedent only | Conditional — new secret object with owner and rotation, not just a workflow file |
| E2. LLM credential in cluster | Job can authenticate to the model | Reuses nothing — Pi `auth.json` is not a cluster credential; a cluster copy is a new decision with blast radius | None | Conditional with privacy review |
| E3. Exposure | Actions form needs none (internal API URL); webhook form would need route + CNP + Authelia posture | No free exposure — identity-plane audit applies | No review-service row today | Not a goal for pilot |

### F. Operational surface

| Capability | What it gives | What it explicitly does NOT give | Current alternative | Gap verdict |
|---|---|---|---|---|
| F1. Runner slot for LLM-latency job | Reviews run on existing `capacity: 2` runner | No free slot — dozens of per-file completions at `OCR_CONCURRENCY` alongside ~15 pr-gate jobs become queue head; capacity raise gated on 48h metrics | 2-slot daemon at measured ceiling | Conditional — SIGNAL + path-filter + concurrency cap, or no pilot |
| F2. GATE vs SIGNAL | SIGNAL gives findings without blocking merge | GATE without a baseline mechanism violates repo doctrine (checker with no baseline cannot be GATE); a stale-baseline gate fails on `0 NEW, N stale` and blocks every PR | `trivy-config-signal` precedent (SIGNAL + accepted-baseline file) | Conditional — SIGNAL only until a recorded baseline + promotion condition exist |
| F3. Maintenance | Pinned CLI + vendored glue + job image digest | No zero-maintenance option — `ocr` releases move (v1.14.4 at audit time), glue tracks Forgejo API quirks, image needs rebuilds | Renovate covers digest bumps, not glue ownership | Cost to weigh in ROI |

## Shipped-vs-planned (auth, policy, version-gated)

- Forgejo PR commenting: **not shipped upstream**; community glue only — verify glue tag against deployed Forgejo version before any slice.
- Bot PAT scopes (`write:repository`, `read:user`): **shipped** Forgejo capability; the missing piece is the homelab-side contract/ESO/rotation wiring, not the platform.
- Passkeys/SSO for the reviewer: N/A — reviewer authenticates as a PAT, humans authenticate via existing Forgejo OIDC. No new identity-plane auth to buy.
- Policy-as-GATE: **not shipped as a safe default** — requires the baseline mechanism this repo demands of every new gate. SIGNAL first, promotion condition written next to it.
- Local tool-calling model quality on Flux/Cilium/SOPS diffs: **unproven** — the single variable that decides whether any of this earns its tokens.

## Conditional ROI (assumptions, not measurements)

Assumptions: single-node cluster, `capacity: 2` runner at ceiling, one human operator, LAN/tailnet LLM gateway available in doctrine but unmeasured for review quality, no cloud-LLM decision recorded, `ocr` v1.14.4 + glue pinned at pilot time.

- Cost of GGA revival: ~1 session (hook + mise pin + doctrine + heartbeat check). Recurring ≈ 0 tokens cluster-side, local tokens only. Benefit: catches `AGENTS.md` violations (labels per ADR-045, Cilium matchLabels per ADR-040, SOPS discipline) before push.
- Cost of `ocr` pilot (SIGNAL, path-filtered, e.g. `apps/** + infrastructure/**`, concurrency capped): one image build + digest pin, one bot identity with rotation, one workflow file, LLM tokens per PR (dozens of completions per review at pilot concurrency). Benefit: line-anchored findings on real PRs, measurable precision/recall on IaC diffs.
- Break-even rule: let `P` = precision of actionable findings on homelab IaC PRs (measured, not vendor-claimed), `R` = reviewer queue delay added to pr-gate (minutes), `M` = monthly maintenance (glue + image + rotation, hours). The pilot earns continuation iff over N≥10 representative PRs: `P ≥ 0.5 actionable` AND `R ≤ +10 min p95` AND `M ≤ 2 h/mo`. Else keep GGA-only and re-test on next `ocr` minor.
- Failure mode prices: GATE without baseline blocks every PR on a moved base; cloud fallback without recorded decision violates the privacy threat model; unwired heartbeat lets either tool rot silently like `.gga` did.

## Final verdict (critical, analytical)

**Worth pursuing — but as a two-track conditional ODD, not as a deep integration today.**

1. **GGA: yes, immediately.** It is the only gap-closer with ~zero marginal cost, and its gap (commit-time standards vs `AGENTS.md`) is one `ocr` structurally cannot cover. The ISO/issue history in T2 does not change this — the tool is a 300s-timeout Bash hook, not a platform. Wire it, pin it, add the heartbeat, document the one paragraph. If it blocks even one ADR-045/ADR-040 violation per month, it pays for itself.

2. **`ocr`: yes as a SIGNAL pilot, no as a deep integration.** The GitHub star explosion measures community hunger for an open CodeRabbit, not production readiness for a single-node Flux homelab with a 2-slot runner and a Forgejo canonical remote. The blocking facts are not hype — they are capacity, glue ownership, model proof, and secret shape. None is fatal, but all four must be answered by measurement before any GATE, webhook service, or cluster workload exists.

3. **What would flip the verdict to full integration:** (a) pilot precision ≥ break-even on ≥10 IaC PRs with the local tool-calling model; (b) runner headroom proven by 48h metrics or a scoped second lane; (c) vendored glue with an owner and a Forgejo-version matrix; (d) recorded data-flow decision (local-only vs named cloud endpoint, telemetry stays off). Until then, stars are not evidence.

Recommended ODD shape when the pilot is authorized: T0 GGA revival (hook + pin + heartbeat), T1 `ocr` SIGNAL pilot (image + `ocr-bot` + one workflow, path-filtered, concurrency-capped), T2 measurement (precision/recall/latency log over N PRs), T3 GATE-or-kill decision with baseline file. Each track with its own commit slice; the T3 decision is the only place a "deep integration" scope may be opened.

## Open questions (genuinely unresolved)

1. Which LLM serves the pilot — local tool-calling model via the LAN gateway, or a named cloud endpoint with a recorded exception to no-cloud-fallback? (Quality and privacy hinge on this; Pi `auth.json` cannot be reused silently.)
2. What is the pilot's path filter and concurrency cap such that pr-gate p95 does not regress on the 2-slot runner?
3. Who owns the vendored `ocr-forgejo` glue + job image + 90d `ocr-bot` rotation, and where is the Forgejo-version compatibility matrix recorded?
4. What is the SIGNAL→GATE promotion condition and baseline file (`tests/security/ocr-accepted.yaml` analogue), so a red gate means NEW findings, never stale ones?
5. What heartbeat prevents the next silent rot (GGA hook presence check and `ocr` version pin staleness)?
6. Star-count hygiene: which `ocr` release tag is the pilot pinned to, and who re-verifies the vendor's precision claim against this repo's diffs?
7. Does any finding class (SOPS payload shapes, `Secret` `.data`, contract paths) need an explicit redaction rule so review traffic never carries MATERIAL secrets?

## Specs covered

T1 (ocr-is-it-open-CodeRabbit + thick-integration analysis), T2 (GGA vs ocr replacement question + functional-gap analysis), T3 (write this audit + final worth-it verdict). No implementation specs — audit only.

## Upstream references (primary sources fetched or directly cited)

- https://github.com/alibaba/open-code-review (repo, releases; config/telemetry/FAQ from `pages/src/content/docs/en/` in clone)
- https://github.com/alibaba/open-code-review/releases (v1.14.4 at audit time)
- https://git.evobug.com/Evobug/ocr-forgejo (Forgejo glue: flow, image, secrets, triggers, anchor gotcha)
- https://github.com/Gentleman-Programming/gentleman-guardian-angel (`docs/commands.md`, `docs/configuration.md`, `docs/integrations.md`)
- https://docs.coderabbit.ai/platforms/overview and https://docs.coderabbit.ai/self-hosted/overview (Forgejo non-support, Enterprise shape)
- https://www.infoq.com/news/2026/09/alibaba-opencodereview/ (disputed independent precision datapoint)
- https://fdeinterviews.com/blog/open-code-review-alibaba-ai-code-review and https://andrew.ooo/answers/alibaba-open-code-review-vs-pr-agent-vs-kodus-vs-coderabbit-2026/ (star-count snapshots — treat as snapshots, not API truth)
- Local: `.gga:1-59`, `mise.toml:79-80`, `.forgejo/workflows/pr-gate.yaml:64-1050,673-728`, `scripts/check-trivy-config.sh:24`, `apps/kustomization.yaml:57`, `contracts/contract.yaml:884-899`, `scripts/host-mint.manifest:29-34`, `apps/forgejo-runner/README.md:3,69-71,145`, `apps/forgejo-runner/base/helm-release.yaml:222-237`, `docs/research/local-llm-privacy-threat-model.md:22-23,44-45`, `docs/conventions/identity-plane-coverage.md:89`, `odd/refine-harness/handoff/t6-lanes.md:27`
