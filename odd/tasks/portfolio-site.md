# ODD: feat/portfolio-site — Public portfolio site (career-signal workload)

**Objective:** ship a public, self-hosted portfolio that maximizes DevOps/SRE/Platform
hiring signal. Three layers: a static content site (Zola) reconciled by Flux, an
operability layer whose monitoring does NOT share fate with the cluster, and one small
read-only FastAPI service as an operated subject.
**Branch:** `feat/portfolio-site`. Worktree is created by the human (agents never run
`wt`/`git worktree`). This file must land on `main` before the worktree branches from it.
**Delivery:** ask-on-risk. Forecast ~1100–1200 authored changed lines (see Forecast), so a
chain strategy must be chosen before the first slice boundary. Chain strategy: **PENDING
user decision at the T2 boundary** (`stacked-to-main` vs `feature-branch-chain`).
**TDD:** off for T1–T6 and T8 — verified there is no test runner for the IaC/markdown/CI
lanes (`pyproject.toml`/`pytest.ini`/`tox.ini` absent; no `test` task in `mise.toml`; CI is
`.forgejo/workflows/pr-gate.yaml`, gates only). For T7 resolve the Python runner explicitly
before writing code; do NOT assume pytest is configured.
**Delegation mandate:** coordinator (parent) synthesizes and writes ZERO edits before
parallel scouts return `file:line` evidence — scouts return evidence only. Runtime has
subagents available (`explore`, `general`, `athanor-author`, `athanor-reviewer`); use them.
Writers are delegated on every task that trips the writer trigger (2+ non-trivial files);
T1 stays inline (single-line fix + verification).

## Specs

- **S1 (goal is operability, not the website).** The site is the vehicle. Every component
  must exist to produce an artifact the user can explain in an interview: pipeline,
  image hygiene, SLO definition, independent monitoring, incident discipline.
- **S2 (no shared fate).** The system that reports the cluster's health must not live on
  the cluster. In-cluster probes (`apps/*/base/observability/probe.yaml`) already exist and
  cannot report a node outage — they die with it. The status data path is off-cluster by
  design, and this reasoning is itself portfolio content.
- **S3 (public surface is read-only).** No auth, no user accounts, no writes, no PII on
  anything publicly reachable. Anything else is a liability a job-seeking homelab does not
  need. Rate limiting on every dynamic endpoint.
- **S4 (self-hosting is the proof, downtime is acceptable and measured).** The site lives
  on the cluster because that is the argument for this role. Availability risk is accepted
  and made visible on the status page, never hidden.
- **S5 (nothing internal is published).** Never publish the homelab repo, raw metrics, raw
  labels, topology, IPs, or versions. Curated content only. The ADR/TIL corpus is content;
  operational detail around it is not.
- **S6 (`src/` lane contract, ADR-074).** Site source and the FastAPI service are
  first-party apps: `src/<app>/` with nested `AGENTS.md`, `Dockerfile`, tests, operator
  `README.md`, digest-pinned image in the Forgejo registry, declared `requests`/`limits`
  per `docs/conventions/hardware-limits.md`. Flux never references `src/`.
- **S7 (governance).** ADR-007 (paths), ADR-026 (placement), ADR-045 (labels SSOT is
  Kustomization), ADR-050 (Gateway API exposure via LB services), ADR-047 (buckets).
  Gates: `branch-name`, L2 render, L3 schema, ADR lint; signals: lint, schema coverage.
- **OUT:** exposing Forgejo or Headscale publicly (rejected: no hiring upside, real attack
  surface); freelancing/lead-generation features (pricing, booking, testimonials);
  CMS, database-backed content editing, comments, analytics that set cookies.

## Deployment Intent

- Stateless? yes (no PVC, no backup; content is files baked into the image)
- Data source? new-empty (ADR/TIL corpus is read from a build-time copy, not runtime state)
- Canonical data? none (site: no datastore; status-api: sqlite read-only index, rebuilt from repo content)
- Exposure? external
- Core intent (one line)? Public portfolio proving DevOps/SRE/Platform operability, self-hosted on the cluster, with monitoring deliberately deployed outside it.

## Tasks

- [ ] **T1 — Unblock the public path (prerequisites).** Route: inline. No public exposure
  is verifiable until this lands. Two blockers, both `file:line`-confirmed:
  (a) TLS secret mismatch — `infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml:45`
  references `athanor-external-wildcard-tls`, but
  `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-public.yaml:7`
  creates `athanor-public-wildcard-tls`. Pick the authoritative name AFTER checking for other
  consumers of either string; do not rename blind.
  (b) External perimeter is closed — no namespace carries `athanor.io/gateway: external`, and
  the Gateway's `allowedRoutes` uses a strict namespace Selector. Confirm this is the intended
  starting state before opening it in T3.
  (c) User-executed, documented only: public DNS records on deSEC for the chosen hostname,
  and the router forward to `192.168.100.240`. Chains (external DNS + TLS + router) have never
  served traffic — treat as unproven, record evidence.
  Checks: `Certificate` Ready=True; secret present in `kube-system`; Gateway listener
  Programmed with a resolvable secret; L2 render + L3 schema green; blocker list closed with
  evidence, or the residual gap written down explicitly.

- [ ] **T2 — `src/portfolio-site`: Zola source + image.** Route: delegated (writer trigger).
  Needs T1's DNS/hostname decision. Generator choice and its evidence: Log L3 + L6 (Zola over
  Hugo/Astro; sourced comparison in `docs/research/zola-evaluation.md`). Multi-stage Dockerfile
  (pinned Zola release binary `ARG`/digest — Zola publishes no `latest` tag, so pin explicitly
  → minimal static runtime), theme selected BEFORE layout work, content skeleton (landing,
  projects, writing, contact), CV asset, `AGENTS.md`, operator `README.md`.
  Template note: Tera is Jinja2/Twig-like, so the author's Python background covers it, but
  Zola 0.23 made Tera stricter — missing variables are hard errors and components do not
  inherit global context. Budget debugging time there; it is the one real unknown in this task.
  Exercises the `src/` lane for the first time (`src/` currently holds only `AGENTS.md`).
  Checks: local build produces `public/`; image pushed with tag + digest to the Forgejo
  registry; `requests`/`limits` declared; path-filtered CI pipeline green; no secrets in `src/`;
  Zola version pinned in the Dockerfile (no floating tag).
  **Slice boundary: chain strategy must be chosen here.**

- [ ] **T3 — `apps/portfolio-site`: deploy + external exposure.** Route: delegated. Load
  skills `helmrelease-baseline`, `namespace-contract`, `internal-app-exposure` (adapt for the
  external axis), `design-cilium-policy`. HelmRelease/Deployment + Service + HTTPRoute on the
  external gateway; namespace gets `athanor.io/gateway: external`; CNP authored; labels only
  in the Kustomization (ADR-045).
  Checks: L1–L4 locally; Flux reconciled; HTTPS reachable from outside with a valid cert;
  internal-only paths still denied; the perimeter label is the only thing that widened.

- [ ] **T4 — Observability core for the site.** Route: delegated. Metrics scraped, Grafana
  dashboard, and an SLO document defining SLIs (availability, p95 TTFB, error rate) with
  targets and a burn-rate alert. Reuse the existing in-cluster probe for the internal view.
  Checks: dashboard renders with real data; SLO doc committed with the numbers and the
  measurement window; alert fires in a deliberate test.

- [ ] **T5 — External prober (the no-shared-fate implementation).** Route: delegated. An
  off-cluster cron (GitHub Action or Cloudflare Worker — decide by which one is cheaper to
  operate, and say why) that hits public endpoints on a schedule and publishes a JSON result
  to a static location. This is the component that makes the status page trustworthy.
  Checks: prober runs with the cluster DOWN and still reports (simulate it, capture evidence);
  JSON schema documented and stable; no cluster-side dependency; failure of the prober itself
  is visible.

- [ ] **T6 — Status page + runbook + first postmortem.** Route: delegated. Static page renders
  the prober JSON as uptime history, including real outages. Runbook for the site (what to do
  when it is down), then a real postmortem after the first incident.
  Checks: status page renders live history; runbook committed; postmortem written from a real
  incident (not hypothetical) or explicitly deferred.

- [ ] **T7 — `src/status-api`: read-only FastAPI service.** Route: delegated. Concrete subject:
  a read-only public API over the decision corpus (ADRs + TILs). Chosen because it is genuinely
  useful, plays to existing Python/data-engineering strength, is safe to expose (public docs,
  no writes, no auth, no PII), and gives a real service to instrument. Scope: FastAPI + SQLite
  FTS5 + cache headers + rate limiting, ~250 lines — small enough that the author can explain
  all of it. Resolve the test runner here before writing code.
  Checks: pytest (once resolved) green; deployed as a second operated workload; Prometheus
  metrics exposed; rate limit verified; endpoint returns only curated public content.

- [ ] **T8 — Content: landing + case studies + CV + contact.** Route: delegated. The actual
  asset. Landing must answer who/what/proof/contact in ~10 seconds; 3–5 case studies including
  the ADR-governance story and the `docs/til` postmortems; CV downloadable; contact path.
  Checks: published; link check green; LinkedIn and GitHub profile point at the site; the
  "10-second test" passes on a cold read.

- [ ] **T9 — Public-surface security review.** Route: delegated to `athanor-reviewer`
  (read-only). Adversarial pass over everything now reachable from the internet against S3/S5.
  Checks: each item carries evidence, not assertion — read-only confirmed, no PII, no secrets,
  no internal topology in output, rate limits verified, CNP reviewed, ADR-074 exit contract met.

## Forecast

Advisory ODD heuristic (~400 authored changed lines per task); this is planning input, not a
cap and never a reason to split artificially or drop tests/docs.

| Task | Est. authored lines |
|---|---|
| T1 | ~15 |
| T2 | ~180 |
| T3 | ~90 |
| T4 | ~70 |
| T5 | ~90 |
| T6 | ~130 |
| T7 | ~260 |
| T8 | ~400 (content dominates) |
| T9 | ~20 |
| **Total** | **~1255** |

Running count is recorded from work-unit commits as they land. Because the forecast exceeds
the delivery budget, a chain strategy is required before the T2 slice boundary.

## Log

- **L1 (verbatim, decision prompt):** "Cual seria el deployment 'portfolio' para el homelab?
  github en si lo es. Pero, pense en exponer un website publico y quizas con mi headscale vpn
  server. Debeira ser mi forgejo instance en si? un quartz o hugo (web framework) webiste? el
  obejtivo es encontrar job en linkedin y freelancing"
- **L2 (verbatim, motivation for shared fate):** "la verdad que eso del 'shared fate' y el
  prober externo es una excelente idea, lo podes guardar en engram y añadir al plan ODD
  borrador de ese webiste-portfolio worktree ahora? asi no lo olvidamos"
- **L3 — Decisions settled with the user (2026-10-17):**
  - Target is **DevOps/SRE/Platform employment** (not freelancing, not general web/backend).
    Therefore self-hosting is evidence, not risk, and downtime is acceptable if measured.
  - **Forgejo exposed publicly: rejected.** GitHub already is the public forge hiring
    pipelines consume; a self-hosted forge adds auth/CVE/spam surface with no hiring upside.
    Its portfolio form is a writeup.
  - **Headscale as portfolio: rejected.** Its public coordination endpoint is an infra
    necessity for own clients, not a portfolio artifact. Portfolio form is a zero-trust/Cilium
    writeup. The invite-only Headscale demo idea stays available but out of scope.
  - **Static site: accepted. Generator REVISED to Zola** (was Hugo). Decided 2026-10-17 from a
    sourced comparison rather than intuition — full report `docs/research/zola-evaluation.md`,
    decision record `architecture/portfolio-generator-choice`. Ranking with reasons:
    **1) Zola** — single ~13.9 MB musl binary, Tera templates (Jinja2/Twig-like, so the
    author's Python background transfers directly), deployed image ~15–20 MB, no npm
    dependency tree at build. Its risks are bus factor 1 (one dominant maintainer: 1044 commits
    vs 16 for the runner-up) and the 0.23 migration precedent (Tera 1→2, shortcodes removed,
    thin migration docs). Both risks are BOUNDED here: content stays portable Markdown and the
    only lock-in is templates — a finite rewrite for ~6–10 pages.
    **2) Hugo** — same single-binary model and a larger theme pool, but Go templates transfer
    nothing to this author, and the pool is not better for portfolios specifically.
    **3) Astro** — the best project institution (63.3k stars, 18 open issues, funded, governed)
    and the wrong fit: content collections require TypeScript, "themes" are fork-and-merge
    starters rather than installable themes, and it has shipped 7 majors in ~4 years (v7 makes
    invalid HTML a hard error and strips whitespace between inline elements). Its decisive
    advantages — islands, SSR, Content Layer — are precisely what this site does not need.
  - **Quartz rejected**: its linked-notes/graph content model reads as a personal wiki, not a
    "hire me" landing. Also not a web framework — it is a static site generator, as are Zola,
    Hugo and Astro. A web framework (Django, FastAPI, Next.js) serves requests at runtime.
  - **The theme axis did not rescue Hugo.** Neither Zola nor Astro ships a portfolio theme
    worth adopting blind (Zola: two weak "portfolio"-tagged themes; Astro: no installable theme
    system at all). Template/markup work is therefore unavoidable in every option, which is
    exactly why the tiebreaker became which template language already transfers — Tera wins.
  - **FastAPI accepted as the live piece, and it must play to Python** (existing strength, ~6
    months data engineering, no Go) rather than introduce a new language.
  - **Progressive delivery ordered intentionally:** T3 is publicly publishable; everything after
    it is bonus. Failure mode to avoid is building the platform instead of the portfolio.
- **L4 — First Engram cross-references:** decision record `architecture/portfolio-site-exposure`;
  discovery record `architecture/public-exposure-readiness` (blocker evidence);
  pattern record `observability/shared-fate-external-probe`.
- **L5 — Self-correction, 2026-10-17 (generator rationale).** The first draft of L3 rejected
  Astro partly on "150–400 MB Node runtime in the image". That was wrong and is withdrawn.
  Verified against `docs.astro.build/en/basics/rendering-modes`: Astro prerenders the whole
  site to static HTML at build time by default, and server rendering only begins once an
  adapter is added. Therefore **every** static-output generator (Hugo, Zola, Astro, 11ty)
  emits the same artifact class — plain files — and the deployed image is equally tiny for
  all of them. The surviving, correct distinction is the **build/CI surface**: Hugo and Zola
  need one pinned binary, Astro/11ty need Node plus an npm dependency tree.
  Consequence for planning: do not spend further budget optimizing raw output size — it does
  not differ meaningfully across static generators. Spend it on the theme and on T8 content.
  Note this correction left the generator decision OPEN rather than settled; L6 closes it with
  sourced evidence and supersedes the Hugo pick.
- **L6 — Generator decision closed by research, 2026-10-17.** Two parallel research workers
  produced sourced reports (Zola and Astro; every claim tagged VERIFIED / INFERRED / UNKNOWN).
  Outcome: **Zola replaces Hugo** as task T2's generator. Evidence summary and reasoning live
  in the revised L3; the Zola report is committed at `docs/research/zola-evaluation.md`.
  Key numbers that drove it: Zola v0.23.6 (2026-09-12), 189 open issues, dominant maintainer
  1044 commits vs 16, ~13.9 MB static binary, Tera ≈ Jinja2; Astro 7.4.0 (2026-10-15), 63.3k
  stars but 7 majors in ~4 years and TypeScript required by content collections; neither has a
  portfolio theme worth adopting blind.
  Process note: one research worker wrote `docs/research/zola-evaluation.md` without being
  asked (research was read-only in scope). Kept deliberately as the decision's evidence trail
  rather than discarded; recorded here because the write was outside the requested scope.
  Commit `5ee9b95` created the file; the L6 revision and the research report are separate
  commits so the evidence and the decision stay independently reviewable.
- Next step: T1 (unblock the public path). Chain strategy decision due at the T2 boundary.
