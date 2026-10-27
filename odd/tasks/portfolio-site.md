# ODD: feat/portfolio-site — Public portfolio site (career-signal workload)

**Objective:** ship a public, self-hosted portfolio that maximizes DevOps/SRE/Platform
hiring signal. Three layers: a static content site (Zola) reconciled by Flux, an
operability layer whose monitoring does NOT share fate with the cluster, and one small
read-only FastAPI service as an operated subject.
**Hostname:** `portfolio.athanor.fyi` — a record inside the owned `athanor.fyi` zone
(deSEC, NS delegated and resolving, verified 2026-10-25 — see L13). Covered by the
`*.athanor.fyi` wildcard once `certificate-public.yaml` migrates. Retires the L7 `dedyn.io`
zero-cost path: the account holds no dedyn zone.
**Branch:** `feat/portfolio-site`. Worktree is created by the human (agents never run
`wt`/`git worktree`). This file must land on `main` before the worktree branches from it.
**Language:** English for all site content (S11). The CV may be bilingual and is a separate
artifact, out of scope here.
**Delivery:** ask-on-risk. Forecast ~1350 authored changed lines (see Forecast), so a chain
strategy must be chosen before the first slice boundary. Chain strategy: **PENDING user
decision at the T3 boundary** (`stacked-to-main` vs `feature-branch-chain`).
**TDD:** off for T1–T7 and T9 — verified there is no test runner for the IaC/markdown/CI
lanes (`pyproject.toml`/`pytest.ini`/`tox.ini` absent; no `test` task in `mise.toml`; CI is
`.forgejo/workflows/pr-gate.yaml`, gates only). For T8 resolve the Python runner explicitly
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
  operational detail around it is not. The concrete allow/deny list is produced in T2.
- **S6 (`src/` lane contract, ADR-074).** Site source and the FastAPI service are
  first-party apps: `src/<app>/` with nested `AGENTS.md`, `Containerfile`, tests, operator
  `README.md`, digest-pinned image in the Forgejo registry, declared `requests`/`limits`
  per `docs/conventions/hardware-limits.md`. Flux never references `src/`.
- **S7 (governance).** ADR-007 (paths), ADR-026 (placement), ADR-045 (labels SSOT is
  Kustomization), ADR-050 (Gateway API exposure via LB services), ADR-047 (buckets).
  Gates: `branch-name`, L2 render, L3 schema, ADR lint; signals: lint, schema coverage.
- **S8 (two audiences, two funnels).** A recruiter scans for ~30 seconds and needs
  who/what/proof/contact. An engineer wants to get lost for two hours. One page cannot
  serve both without serving neither, so the landing offers both doors explicitly.
- **S9 (content is specified before infrastructure).** Routes determine templates, templates
  determine theme. Content specification therefore precedes the site build (T2 before T3),
  not the other way around.
- **S10 (honest positioning).** The author is a career-changer with ~9–12 months of programming experience (first role in data engineering, left completely for Kubernetes/homelab work — corrected 2026-10-26, was "~6 months data-engineering") and no professional DevOps/SRE tenure. The site must not imply
  otherwise. The claim is *demonstrable capability*, not seniority; the CV stays truthful.
  Inflation detected in an interview costs the opportunity outright.
- **S11 (language: English).** Decided 2026-10-17 (L11). All site content is written in English,
  because English is the working language of the field and the one a recruiter screening for
  international remote roles reads — which is the author's stated direction. The CV is a separate
  artifact and may be bilingual; that does not add a language axis to this plan.
- **S12 (there IS a first publishable cut, and it is mandatory).** The site must be publicly
  reachable and useful as soon as T4 lands and the landing page exists; everything after is bonus
  and is cut without guilt. Rationale: this plan's stated failure mode is building the platform
  instead of the portfolio (L8), and a ten-task plan with no stopping rule contradicts that.
  Concretely, the first cut publishes `/`, `/about`, `/architecture`, `/projects` and `/colophon`.
  `/decisions`, `/incidents`, `/writing`, `/status` and the T8 API are follow-on. `/cv` is deferred
  entirely until the CV artifact exists.
- **OUT:** exposing Forgejo or Headscale publicly (rejected: no hiring upside, real attack
  surface); freelancing lead-gen features (pricing, booking, testimonials); CMS, DB-backed
  editing, comments, cookie analytics. (`athanor.fyi` owned 2026-10-25, Porkbun — it is the
  site zone directly, no migration; see L13.)

## Deployment Intent

- Stateless? yes (no PVC, no backup; content is files baked into the image)
- Data source? new-empty (ADR/TIL corpus is read from a build-time copy, not runtime state)
- Canonical data? none (site: no datastore; status-api: sqlite read-only index rebuilt from repo content)
- Exposure? external — `portfolio.athanor.fyi`, public read-only
- Core intent (one line)? Public portfolio proving DevOps/SRE/Platform operability, self-hosted on the cluster, with monitoring deliberately deployed outside it.

## Information architecture

The route map is normative for T3/T9. It also states which page justifies which component.

| Route | Audience | Content | Source | Justifies |
|---|---|---|---|---|
| `/` | Recruiter (30s) | name, target role, 4 proof bullets **with numbers** (live-counted at build — ADRs, TILs, apps, single node; 89/56/10 on 2026-10-26, never hardcoded), CV CTA, availability, both funnels | synthesis | S8 |
| `/cv` | Recruiter | PDF + print-friendly HTML from one source — **DEFERRED**: lands only once the CV artifact exists, so it is not part of the first publishable cut (S12) | CV in YAML | — |
| `/architecture` | Engineer | flagship case study: single-node constraint, 5 Flux layers, zero-trust Cilium, exposure model, secrets, storage + diagrams | ADRs | — |
| `/decisions` | Engineer | the ADR corpus, navigable and searchable | curated ADRs + **T8 API** | T8 |
| `/incidents` | SRE | real postmortems: timeline, impact, root cause, action items | `docs/til/` | — |
| `/projects` | both | 4–5 short cases: CI pipeline, Forgejo+runners, Headscale, the API itself | repo | — |
| `/status` | both | real uptime, SLO, outages **included** | external prober (T6) | T5, T6 |
| `/writing` | Engineer | blog + RSS | TILs + new | — |
| `/about` | both | the real story, what is sought, contact | — | S10 |
| `/colophon` | Engineer | "this site runs on the cluster it describes, with monitoring deliberately outside it" | — | S1, S2 |

Two structural notes. `/decisions` is what makes T8 (the FastAPI service) a product instead
of decoration — without it, the API has no job. `/colophon` is where the shared-fate
reasoning becomes visible to a reader instead of staying buried in an ADR.

## Tasks

- [ ] **T1 — Unblock and verify the public path.** Route: inline. No public exposure is
  verifiable until this lands. Sub-decisions are FIXED (re-scoped L13 2026-10-25): hostname
  `portfolio.athanor.fyi`, owned-zone path, `*.athanor.fyi` wildcard cert.
  (a) TLS secret mismatch — `infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml:45`
  references `athanor-external-wildcard-tls`, but
  `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-public.yaml:7`
  creates `athanor-public-wildcard-tls`. Pick the authoritative name AFTER checking for other
  consumers of either string; do not rename blind.
  (b) Confirm the external perimeter is closed — no namespace carries `athanor.io/gateway: external`
  and the Gateway's `allowedRoutes` uses a strict namespace Selector. Confirm this is the intended
  starting state before opening it in T4.
  (c) Confirm `athanor.fyi` is in the deSEC account — DONE 2026-10-25: UI `domain management`
  shows exactly it (1-1 of 1); `dig NS athanor.fyi` → `ns1.desec.io`/`ns2.desec.org`. API writes
  BLOCKED same day: `GET /domains/` and record POST both 401 with both Vault props
  (`api_token`, legacy `api-token`) — stored token invalid provider-side, needs human rotation
  before any CLI write. In-repo note: the issuer file still selects `dnsZones: ["dedyn.io"]`
  (owned by `desec-io-integration.md` U2) and the spec's `desec-api-token` name is stale
  (actual: `cert-manager-secrets`, see `cluster-issuer-desec-io.yaml:17-22`).
  (d) Add an `A` record `portfolio` inside `athanor.fyi` pointing at the public IP
  (shell egress observed 45.239.62.110, UNCONFIRMED vs router WAN — see T1(e)). BLOCKED
  2026-10-25 on the T1(c) 401 — retry the API POST after token rotation. The IP is
  dynamic — a DDNS updater is required and is part of this task, not an afterthought.
  (e) USER-EXECUTED, documented only: verify reachability from outside. Detect CGNAT by
  comparing the router WAN IP against an external IP lookup (100.64.0.0/10 or RFC1918 plus a
  differing public IP means CGNAT). Test whether the ISP blocks inbound 80/443. Read the ISP
  acceptable-use policy — residential plans often prohibit running servers.
  Checks: `Certificate` Ready=True; secret present in `kube-system`; Gateway listener
  Programmed; `dig` resolves the new name; HTTPS from an external network returns the expected
  certificate; L2 render + L3 schema green; blockers closed with evidence or the residual gap
  written down explicitly.

- [x] **T2 — Content specification and curation rule.** Route: delegated (writer trigger). CLOSED conditionally L15 (structure approved blanket, voice = author's granular pass).
  No page may be written before this closes (S9). Produces, as committed artifacts:
  (a) the route map above, frozen for T3; (b) an explicit **allow/deny list** for publishing
  from the ADR/TIL corpus — deny internal IPs, internal hostnames, topology, version pins,
  account identifiers, and anything under `*secret*`/`*credential*`/`*key*` paths; allow
  decisions, tradeoffs, postmortem narratives, and redacted diagrams; (c) the honest
  positioning statement per S10, including what must NOT be claimed; (d) social metadata
  requirements — Open Graph per page plus canonical URLs, because a LinkedIn link without a
  preview does not get clicked; (e) the analytics decision, privacy-respecting and
  cookie-free, self-hosted or nothing at all; (f) the accessibility/performance budget
  (Lighthouse 100) as an acceptance criterion rather than a nice-to-have; (g) the **contact email
  vehicle** — it must NOT be a dynamic-DNS hostname (`*.dedyn.io` and free DDNS providers carry
  poor aggregate infrastructure reputation per threat-intel research), so use a managed provider
  or registrar forwarding, with the mail path independent of the site's hosting IP. Update 2026-10-25: `contact@athanor.fyi` forward to direct Proton exists; it dies on NS delegation to deSEC, so mail needs a post-delegation replan (recorded debt, not a T2 blocker); (h) the
  **identity consistency rule** — the public handle and the legal name must appear consistently
  across the site, LinkedIn and GitHub, because verification practice treats unexplained
  mismatches as friction. Decided 2026-10-25: printed identity is the real full name **Leandro Etcheverry**; dev handle `@aner`/`anerleon` (GitHub) shown alongside with explicit linkage on `/about`; `athanor` names the platform built, never the person (see identifier triad, L12); (i) the **redaction enforcement mechanism** — decide WHERE the allow/deny
  list is applied, and pick the design that cannot leak: the published corpus is materialized as a
  build-time subset and NOTHING downstream ever sees the full internal corpus. Concretely, T8's
  sqlite index must be built FROM the published subset so there is nothing to filter at runtime;
  two independent enforcement points that can diverge is exactly the failure this avoids;
  (j) the **indexing/metadata decision** — whether the site should be findable when someone
  searches the author's name is a different question from ranking for "DevOps", and it drives
  `robots.txt`, `sitemap.xml` and canonical URLs. Decide it explicitly rather than by default.
  Evidence shape worth holding onto while writing: the site is a CONVERSION asset for a reader who
  already arrived, NOT a discovery channel. So Open Graph tags and clear identity outrank keyword
  SEO, and SEO is not worth optimizing for.
  Checks: route map committed; deny/allow list committed with examples from the real corpus;
  positioning statement explicitly approved by the user; analytics and budget decisions recorded
  with an owner; contact email vehicle decided and recorded separate from the site host.
  **This is a gate: T3 does not start until T2 is closed.**

- [x] **T3 — `src/portfolio-site`: Zola source + image.** Route: delegated (writer trigger). CLOSED (skeleton verified: local build green, podman rebuild green, no push). Chain boundary reached — see L16.
  Needs T2. Generator rationale: L3 + L6 (Zola over Hugo/Astro; sourced report
  `docs/research/zola-evaluation.md`). Multi-stage Containerfile with the Zola release binary
  pinned by version or digest — Zola publishes no `latest` tag, so a floating tag is a silent
  failure mode. Theme selected BEFORE layout work. Content skeleton for the frozen route map,
  CV asset, `AGENTS.md`, operator `README.md`. Exercises the `src/` lane for the first time
  (`src/` currently holds only `AGENTS.md`).
  Template note: Tera is Jinja2/Twig-like so the author's Python background covers it, but
  Zola 0.23 made Tera stricter — missing variables are hard errors and components do not
  inherit global context. Budget debugging time; this is the one real unknown in this task.
  Checks: local build produces `public/`; image pushed with tag + digest to the Forgejo
  registry; `requests`/`limits` declared; path-filtered CI pipeline green; no secrets in
  `src/`; Zola version pinned.
  **Slice boundary: chain strategy must be chosen here.**

- [x] **T4 — `apps/portfolio-site`: deploy + external exposure.** Route: delegated. CLOSED in branch (L19); live checks (reconcile, HTTPS, inbound) post-merge. Load
  skills `helmrelease-baseline`, `namespace-contract`, `internal-app-exposure` (adapt for the
  external axis), `design-cilium-policy`. HelmRelease/Deployment + Service + HTTPRoute on the
  external gateway for `portfolio.athanor.fyi`; namespace gets
  `athanor.io/gateway: external`; CNP authored; labels only in the Kustomization (ADR-045).
  **Two designs this task owns that the first draft missed.** (1) *Artifact shared fate*: the
  Forgejo registry and the runners run on the SAME single node that serves the site, so losing the
  node loses the site AND the ability to rebuild or redeploy it. S2 covers monitoring only. State
  the recovery path explicitly and test it, or record the residual gap honestly. (2) *Edge and
  abuse*: the site is served from a residential connection with no CDN, so the real p95 is decided
  by the uplink UPLOAD bandwidth — measure it, do not assume — and a trivial flood saturates the
  uplink and takes down the whole household's internet, not just the site. Decide the mitigations
  (edge rate limiting, timeouts, response size caps) and write the honest failure statement.
  Checks: L1–L4 locally; Flux reconciled; HTTPS reachable from outside with a valid cert;
  internal-only paths still denied; the perimeter label is the only thing that widened; the
  recovery path stated and tested or the gap recorded; uplink bandwidth measured and the abuse
  mitigations decided.

- [ ] **T5 — Observability core for the site.** Route: delegated. Metrics scraped, Grafana
  dashboard, and an SLO document defining SLIs (availability, p95 TTFB, error rate) with
  targets and a burn-rate alert. Reuse the existing in-cluster probe for the internal view.
  Checks: dashboard renders with real data; SLO doc committed with the numbers and the
  measurement window; alert fires in a deliberate test.

- [ ] **T6 — External prober (the no-shared-fate implementation).** Route: delegated.
  Needs T2's analytics/vehicle decision. An off-cluster scheduled job (GitHub Action or
  Cloudflare Worker — decide by operating cost, and say why) that hits public endpoints and
  publishes a JSON result to a static location. This is what makes the status page
  trustworthy.
  Checks: prober runs with the cluster DOWN and still reports (simulate it, capture
  evidence); JSON schema documented and stable; no cluster-side dependency; failure of the
  prober itself is visible.

- [ ] **T7 — Status page + runbook + first postmortem.** Route: delegated. Static page
  renders the prober JSON as uptime history, including real outages. Runbook for the site
  (what to do when it is down), then a real postmortem after the first incident.
  Checks: status page renders live history; runbook committed; postmortem written from a real
  incident (not hypothetical) or explicitly deferred.

- [ ] **T8 — `src/status-api`: read-only FastAPI service.** Route: delegated. Concrete
  subject: a read-only public API over the decision corpus, backing the `/decisions` route.
  Chosen because it is genuinely useful, plays to existing Python/data-engineering strength,
  is safe to expose (public docs, no writes, no auth, no PII), and gives a real service to
  instrument. Scope: FastAPI + SQLite FTS5 + cache headers + rate limiting, ~250 lines —
  small enough that the author can explain all of it. Resolve the test runner here before
  writing code.
  Checks: pytest (once resolved) green; deployed as a second operated workload; Prometheus
  metrics exposed; rate limit verified; returns only content allowed by T2's list.

- [ ] **T9 — Content authoring for the frozen route map.** Route: delegated. The actual
  asset. Write `/`, `/about`, `/architecture`, `/decisions` intro, `/incidents`,
  `/projects`, `/cv`, `/colophon` per T2's specification and T2's deny list.
  Checks: every route in the map exists; link check green; every published ADR/TIL passes the
  T2 deny list; the 10-second test passes on a cold read; LinkedIn and GitHub profile point at
  the site. `/projects` and `/architecture` carry curated, redacted screenshots (Grafana,
  Hubble, Longhorn) instead of exposed UIs — decided 2026-10-25, no internal UI is ever published.

- [ ] **T10 — Public-surface security review.** Route: delegated to `athanor-reviewer`
  (read-only). Adversarial pass over everything now reachable from the internet, against S3,
  S5 and T2's deny list.
  Checks: each item carries evidence, not assertion — read-only confirmed, no PII, no secrets,
  no internal topology in output, no denied item published, rate limits verified, CNP
  reviewed, ADR-074 exit contract met.

- [x] **T11 — Public exposure via Cloudflare Tunnel (free) + DNS move to Cloudflare.** (closed L24 2026-10-27, PR #176) Route:
  delegated (writer trigger on 2+ non-trivial files). Decided L22: residential NAT/ISP path
  exhausted, FOSS relays need a VPS, $5/mo rejected for now — the hiring goal is the k8s
  work, and the tunnel preserves all of it. The Gateway + HTTPRoute + CNP from T4 stay as
  the in-cluster path (fallback, intact); the tunnel is an ADD-ON, not a replacement.
  Human CF-side first (dashboard, ~15 min): create account (free, email) → add `athanor.fyi`
  zone → change NS at Porkbun to Cloudflare's pair → wait propagation → create a
  remotely-managed tunnel → put the token in Vault at
  `secret/k8s/cloudflared/tunnel-token` (never pasted in chat) → tell the parent.
  Then: ESO ExternalSecret + `secrets/contract.yaml` stanza (naming rule) + cloudflared
  Deployment (official image pinned by digest, `--no-autoupdate`, 1 replica on the single
  node, ingress `https://portfolio-site:8080` + `originServerName`, zone SSL Full Strict)
  + CNP egress-only (TCP/UDP 7844 to `*.argotunnel.com`, DNS via global allow) + CNAME
  `portfolio → <tunnel-id>.cfargotunnel.com` (proxied) in CF DNS. Retirements recorded,
  not executed silently: the deSEC zone becomes inactive after the NS move (account kept);
  the DDNS updater becomes redundant (nothing public points at the home IP anymore) and is
  removed in a later slice; cert-manager DNS-01 migrates deSEC→Cloudflare API token in U2's
  lane (same ESO pattern). S4 honest statement amended: edge TLS terminates at Cloudflare
  (visitor-facing cert is theirs; origin keeps its own LE under Full Strict), acceptable
  because the site is read-only public content with no forms/login/cookies — re-evaluate if
  that ever changes. Privacy note: CF sees cleartext request metadata by design.
  Checks: tunnel Healthy in dashboard; `dig portfolio.athanor.fyi` → CF edge; friend retest
  from outside returns 200 + real HTML; origin cert still valid (Full Strict green); L2/L3
  gates green; deSEC/retirement notes committed.

## Forecast

Advisory ODD heuristic (~400 authored changed lines per task); this is planning input, not a
cap and never a reason to split artificially or drop tests/docs.

| Task | Est. authored lines |
|---|---|
| T1 | ~20 |
| T2 | ~120 |
| T3 | ~180 |
| T4 | ~90 |
| T5 | ~70 |
| T6 | ~90 |
| T7 | ~130 |
| T8 | ~260 |
| T9 | ~400 (content dominates) |
| T10 | ~20 |
| T11 | ~60 |
| **Total** | **~1440** |

Running count is recorded from work-unit commits as they land. Because the forecast exceeds
the delivery budget, a chain strategy is required before the T3 slice boundary.

## Log

- **L1 (verbatim, decision prompt):** "Cual seria el deployment 'portfolio' para el homelab?
  github en si lo es. Pero, pense en exponer un website publico y quizas con mi headscale vpn
  server. Debeira ser mi forgejo instance en si? un quartz o hugo (web framework) webiste? el
  obejtivo es encontrar job en linkedin y freelancing"
- **L2 (verbatim, motivation for shared fate):** "la verdad que eso del 'shared fate' y el
  prober externo es una excelente idea, lo podes guardar en engram y añadir al plan ODD
  borrador de ese webiste-portfolio worktree ahora? asi no lo olvidamos"
- **L3 — Decisions settled with the user (2026-10-17):** target is **DevOps/SRE/Platform
  employment**, so self-hosting is evidence and downtime is acceptable if measured. Forgejo
  public exposure rejected. Headscale as portfolio rejected. Static site accepted. Generator
  **revised to Zola** (was Hugo) from a sourced comparison — full report
  `docs/research/zola-evaluation.md`, decision record `architecture/portfolio-generator-choice`.
  Ranking: **1) Zola** (single ~13.9 MB musl binary, Tera templates that transfer from the
  author's Python, ~15–20 MB image, no npm tree; risks are bus factor 1 and the 0.23 Tera 1→2
  migration, both BOUNDED because content stays portable Markdown and only templates lock in).
  **2) Hugo** (same single-binary model, larger theme pool, but Go templates transfer nothing
  and the pool is not better for portfolios specifically). **3) Astro** (best project
  institution — 63.3k stars, 18 open issues, funded, governed — and the wrong fit: content
  collections require TypeScript, themes are fork-and-merge starters rather than installable
  themes, 7 majors in ~4 years; v7 makes invalid HTML a hard error and strips whitespace
  between inline elements). Its decisive advantages — islands, SSR, Content Layer — are
  precisely what this site does not need.
  Quartz rejected: its linked-notes/graph content model reads as a personal wiki, not a
  "hire me" landing. Also not a web framework — it is a static site generator, as are Zola,
  Hugo and Astro. A web framework (Django, FastAPI, Next.js) serves requests at runtime.
  The theme axis did not rescue Hugo: neither Zola nor Astro ships a portfolio theme worth
  adopting blind, so template work is unavoidable in every option — which is why the
  tiebreaker became which template language already transfers.
  FastAPI accepted as the live piece and must play to Python rather than introduce a new
  language.
- **L4 — First Engram cross-references:** decision record `architecture/portfolio-site-exposure`;
  discovery record `architecture/public-exposure-readiness` (blocker evidence);
  pattern record `observability/shared-fate-external-probe`; decision record
  `architecture/portfolio-generator-choice`; discovery record `infrastructure/domain-strategy`.
- **L5 — Self-correction (generator rationale).** The first draft rejected Astro partly on
  "150–400 MB Node runtime in the image". Wrong and withdrawn: Astro prerenders the whole site
  to static HTML at build time by default (verified,
  `docs.astro.build/en/basics/rendering-modes`), so every static-output generator emits the
  same artifact class and the deployed image is equally tiny. The surviving distinction is the
  build/CI surface. Consequence: do not optimize raw output size; spend the budget on the theme
  and on content.
- **L6 — Generator decision closed by research, 2026-10-17.** Two parallel research workers
  produced sourced reports (Zola and Astro; every claim tagged VERIFIED / INFERRED / UNKNOWN).
  Process note: one worker wrote `docs/research/zola-evaluation.md` without being asked
  (research was read-only in scope). Kept deliberately as the decision's evidence trail;
  recorded here because the write was outside the requested scope. Evidence and decision were
  committed separately so each stays independently reviewable.
- **L7 — Hostname decided, zero cost, 2026-10-17.** The site goes to
  `portfolio.athanor.dedyn.io`: an `A` record inside the **existing** `athanor.dedyn.io` zone,
  covered by the **existing** `*.athanor.dedyn.io` wildcard certificate. No new domain, no new
  certificate, no cost. A paid domain is deferred, not rejected — migrating later is a record
  change plus a hostname, and would additionally require adding the new zone to
  `cluster-issuer-desec-io.yaml`'s `dnsZones` selector.
  Correction to our own research, recorded because it mattered: the first pass read the desec.io
  homepage, MISSED the banner stating that **`.dedyn.io` registration is suspended** ("A recent
  spike with 5-digit numbers of abusive domain registrations required excessive manual
  handling, which was not sustainable. .dedyn.io registration is now suspended until further
  notice. Do NOT email us for exceptions."), and reported it as "no announcement of shutdown
  found". The user was right and our report was a false negative.
  Precise status, verified at `desec.readthedocs.io/en/latest/dns/domains.html`: the suspension
  concerns REGISTERING NEW `.dedyn.io` names, not a service shutdown, and not hosting a domain
  you own. A registration suspension does not revoke existing domains. Also verified: `dedyn.io`
  names are limited to ONE PER ACCOUNT and deeper names cannot be registered — but they CAN be
  created as records inside the registered zone, which is exactly the mechanism this task uses.
  UNVERIFIED: whether deSEC still accepts new own-domain hosting (the homepage banner could not
  be fetched from here). Not needed for the chosen path; matters only if a paid domain is added.
  Reference data for any later paid-domain decision (Porkbun, USD, reg → renewal): `.fyi`
  $5.66 → $5.66 flat; `.dev` $8.75 → $12.87; `.com` $11.08 flat; vs the cheap-TLD traps
  `.xyz` $2.04 → $14.21; `.tech` $6.99 → $50.98; `.io` $28.12 → $51.80.
  **Domain availability, checked 2026-10-17.** Method: `dig NS` + `dig A` (both empty means
  unregistered), corroborated by RDAP. Caveat worth keeping: RDAP via rdap.org returned FALSE
  "available" readings for `.io` and `.sh`, which `dig` caught — trust `dig` first.
  TAKEN under `athanor.`: `dev com net org io sh me cloud tech xyz app systems studio works
  tools site pro run cc ai info biz`.
  AVAILABLE under `athanor.`: `fyi engineer codes network host page space online team gg is`.
  Prices for the available ones: `.fyi` $5.66 → **$5.66 flat**; `.page` $10.81 → **$10.81 flat**;
  `.gg` $51.80 → $51.80 flat but expensive; `.codes` $4.63 → **$63.34**; `.host` $4.63 →
  **$81.87**; `.network` $4.63 → $31.41; `.engineer` $9.78 → $35.53; `.online` $1.96 → $28.84;
  `.space` $1.96 → $26.26; `.team` $4.63 → $32.44.
  So among available names exactly TWO have a sane flat renewal: `.fyi` and `.page`.
  `.page` is HSTS-preloaded at TLD level (`"policy": "public-suffix", "mode": "force-https",
  "include_subdomains": true`, verified against the Chromium preload list), so it carries the same
  forced-HTTPS property that was the only technical argument for `.dev` — while `.dev` itself is
  NOT purchasable at retail. `.fyi` is not preloaded.
  Honest recalibration: the forced-HTTPS property is a real technical characteristic with
  near-zero hiring impact. It is not worth roughly double the price on those grounds alone.
  **Scope note: none of this changes T1.** The zero-cost path stands; the paid domain stays
  deferred. The remaining open question is the NAME, not the TLD (see L9).
- **L8 — Planning gaps closed 2026-10-17.** The first draft treated content as the placeholder
  "landing + case studies + CV + contact", which is a category rather than a plan, and placed it
  after the infrastructure work. That was an ordering error: routes determine templates and
  templates determine theme, so content specification now gates the site build (S9, T2). Seven
  gaps were identified and are now owned: hostname (closed, L7), publish/withhold rule (T2),
  honest positioning (S10, T2), social metadata (T2), analytics decision (T2), performance and
  accessibility budget (T2), and the two-audience funnel design (S8, mandatory because a
  recruiter scans for 30 seconds while an engineer wants two hours).
  Content strategy note: the differentiator is not the website but the corpus — 85 ADRs, 43
  TILs/postmortems, 29 conventions, 38 guides, 10 apps, all verified at the time of writing.
  The strongest SRE signal available is the postmortems, shown honestly.
  Risk note: this project's failure mode is building the platform instead of the portfolio.
  The site must be published early and improved in public; publishing effort must not crowd out
  applying for jobs, since LinkedIn plus CV plus a GitHub profile README deliver most of the
  value within days while the site only amplifies it.
- **L9 — The open question is the NAME, not the TLD (2026-10-17).** Prompted by the user asking
  whether a different TLD would be "more optimal" and whether "athanor" itself should be
  reconsidered. Conclusion: the TLD axis is nearly exhausted and mostly cosmetic; the name axis
  is the one with real consequences.
  TLD axis: `athanor.dev` is REGISTERED, so the earlier "+$7/yr for `.dev`" framing was invalid —
  it is not a price question, and a one-word `.dev` on the aftermarket would cost far more than a
  retail registration. Only `.fyi` and `.page` are both available and cheap with a flat renewal.
  Name axis: "athanor" is the PLATFORM identity — literally the `athanor.io/` label prefix used
  across this repo — and the site's content is about that platform, so the name is internally
  coherent. But a URL printed on a CV and a LinkedIn profile has a different job: unambiguous
  identification. "athanor" is memorable yet requires explanation, and it does not name the
  person. A name-based domain does that for free.
  Evidence status, stated honestly: no rigorous evidence was found (no study, recruiter survey, or
  hiring-manager experiment) comparing personal-name and brand-name domains for hiring outcomes.
  Every available source is anecdote. The reasoning above is reasoning, not data, and is recorded
  as such so it is not later mistaken for a finding.
  Recommendation on record: keep "athanor" as the platform brand and consider a name-based domain
  for the CV/LinkedIn link. This is OPTIONAL and deferrable and does not gate any task.
  Open input needed: the person's name or preferred handle, so availability can be checked across
  the cheap-and-stable TLDs before recommending anything.
  Correction to our own earlier work, again: the `.dev` option was offered in conversation without
  checking availability first. Availability must be verified before an option is presented, and
  `dig` is the authoritative check (RDAP alone produced false "available" results).
- **L10 — Scope boundary, and the career context kept OUT of this plan (2026-10-17).** The user
  drew the boundary explicitly: this plan is for the WEBSITE, the CV comes after it, and the
  "bureaucratic" thread was context offered as potentially useful, not work to be scheduled. What
  was learned about the job hunt itself — that the user has no prior employment, that inbound
  applications are 43–52% of hires, that a personal URL is a conversion asset rather than a
  discovery channel, that no rigorous evidence shows a handle harming hiring while verification
  practice punishes unexplained identity mismatches, and the Argentine public facts (ARCA
  replacing AFIP; Monotributo / Autónomos / Responsable Inscripto; Ley 27.802's change to the
  employment presumption; the "falsos monotributistas" hazard for a first job; export invoicing
  and payment-platform facts) — is recorded in Engram as `career/first-job-strategy`, NOT here.
  Rationale: the CV, LinkedIn optimization, application cadence, tax registration and payment
  rails are separate artifacts with separate plans; folding them in would blur this plan's
  objective and inflate its forecast. Only the parts that change the SITE were folded in, and they
  landed in T2 as items (g) and (h).
  Domain note added here: `aner.dev` is registrable ($8.75 → **$12.87**, HSTS-preloaded) alongside
  `athanor.fyi` ($5.66 flat), so a personal-handle domain and a platform domain are both available.
  The paid domain remains deferred and gates no task.
- **L11 — Adversarial audit of this plan, 2026-10-17.** The user asked whether anything remained
  unanalyzed. Eight gaps were found, two of them defects in this document:
  (1) the site language was never decided; (2) T9's content is the only part that cannot be
  delegated to an agent, so it is the CRITICAL PATH, not a cheap task; (3) no cut line existed;
  (4) T9 required `/cv` while the scope defers the CV, so T9 could not close; (5) the redaction
  mechanism was never designed and T8's runtime filtering was a leak surface; (6) artifact shared
  fate was unanalyzed; (7) residential uplink physics and abuse were untouched; (8) the
  name-discoverability nuance was glossed.
  Resolutions: **English** chosen for the site (S11); a first publishable cut defined (S12); `/cv`
  marked DEFERRED in the route map; T2 gained (i) redaction enforcement and (j) the indexing
  decision; T4 gained the recovery path and the edge/abuse designs.
  Still open by nature: (2) content authorship belongs to the author — agents can extract raw
  material and structure drafts, but the voice does not delegate; (7) the uplink measurement needs
  the author's network.
  Process note, recorded because it is the lesson: an architecture-first plan can be internally
  consistent and still be missing the decisions that determine whether it can be FINISHED. This
  audit was triggered by the user's challenge, not by our own process. A plan review should include
  a "what did we never decide" pass by default.
- **L12 — Owned domain, identity, hub, brand layer, skill gap (2026-10-25).** `athanor.fyi` purchased (Porkbun, $5.66 flat renewal, auto-renew + lock ON); zone created in deSEC, NS delegation to `ns1.desec.io`/`ns2.desec.org` propagating, DS loaded at Porkbun. First cut stays zero-cost on `dedyn.io` (S12 unchanged); migration is a T4 follow-up (record change + hostname + `dnsZones` + apex cert — pattern already proven by `certificate-public.yaml` apex+wildcard).
  Identity closed (T2-h): **Leandro Etcheverry**, `@aner`/`anerleon` alongside with linkage, `athanor` = platform. Repo naming (corrected same-day — the repo is split-brained: GitHub `aner/homelab`, canonical Forgejo `forgejo_admin/athanor` per push/remote evidence): converge on `athanor` everywhere. Forgejo stays untouched (canonical; `clusters/athanor/sources/forgejo-git.yaml` + `flux-instance.yaml` point there); rename GitHub `homelab`→`athanor` (GitHub redirects web+git, cheap) and update the ~9 `aner/homelab` refs (NOTICE, ADR-031, conventions, tofu OIDC, codeberg sources); local `homelab.*` dir names are cosmetic. `homelab` remains the generic category word, not the name.
  Hub (primary-link rule, S8): portfolio is the primary link everywhere — recruiter budget admits no extra hop; hub is a links page reached FROM the portfolio for the explorer, never a bare redirect. Hostname map (T4 follow-up): apex `athanor.fyi` hub; `portfolio.athanor.fyi` site; `cv.athanor.fyi` 302 to canonical `/cv` (single source); `/status` in-site plus raw prober JSON as fallback. `RequestRedirect` is spec-supported but first in-repo use (all `apps/**/route-*.yaml` are internal path-match, no `hostname:`) — minor risk owned by the follow-up.
  Brand layer: alchemy (athanor = the furnace) is narrative, not components — theme the story (README, `/about`, `/colophon`), keep component names boring, no frontend project now (L8).
  Skill gap found 2026-10-25: no skill authors external HTTPRoutes. `internal-app-exposure` is internal-only by contract (external explicitly out of scope); `workload-decision-review` has no route/URL/TLS decision gate. T4 currently adapts the internal skill for the external axis — propose an `external-app-exposure` skill (external gateway parentRefs, hostname, TLS/cert selection, `athanor.io/gateway: external` label, LB per ADR-050) before T4, via the skill-creator flow.
  References: explore `mvodks87` (doc anchors), explore `mvodks8y` (redirect usage NOT-FOUND, apex+wildcard SUPPORTED); `onedr0p/home-ops` README + Gatus `status.turbo.ac` (kromgo badge pattern: public badges without exposing Prometheus — reusable for the repo README); status stack precedent is Gatus + kromgo, input to the T6 platform decision.
- **L13 — Re-scope T1 to the owned zone (2026-10-25).** User evidence: "ya cree athanor.fyi en 'domain management', el DNS propagation ya fue succesful" (`dig NS athanor.fyi` → `ns1.desec.io`/`ns2.desec.org`); the account holds exactly one domain (1-1 of 1) — no dedyn zone exists and none can be created (new `.dedyn.io` registration suspended, L7), so the L7 zero-cost path is retired, superseding L7/L12 on this point. User: "confirmo el re-scope de T1. Si es el mas optimo" and "si podes hacer la creacion por cli API, hacelo. te autorizo a hacerlo." Agent execution same day: API reachable (401 unauthenticated as expected) but the stored Vault token is invalid — `GET /domains/` and record POST both 401 with both props (`api_token`, legacy `api-token`, ADR-095); validity established by effect only, no value printed. BLOCKER: human provider-side token rotation required before any CLI write (no agent path mints a token). `certificate-public.yaml` dnsNames migrated to the `athanor.fyi` pair in this branch; issuer `dnsZones` stays with `desec-io` U2. Shell-egress IP (45.239.62.110) UNCONFIRMED vs router WAN — T1(e) still human.
- **L14 — T1(e) external proof deferred to T4 checks by user decision (2026-10-26).** Static mappings verified in the router UI (2 rules Enable, WAN `1_INTERNET_R_VID_100`, internal `.240`, external host any; `:80` TCP + 80–80/80–80; `:443` no protocol selector). Hairpin from LAN: `refused` on 80 and on TCP 443 — consistent with forward-live plus nothing listening pre-T4; router-originated RST not excluded, so encouraging but not proof. The external curl + AUP read stay human and ride with T4's `HTTPS reachable from outside` check instead of blocking review. User: "y si no puedo hacer esa prueba? podemos proseguir avanzando?" — answer yes, nothing closable is lost: the definitive inbound test needs a listener (T4) to be unambiguous anyway.
- **L15 — Background correction + skeleton-first order + blanket T authorization (2026-10-26).** User verbatim: "no, ya no soy data engineer; data engineering fue mis primeros 9-12 meses en programacion, lo deje completamente por k8s y este homelab." S10 corrected accordingly (tenure rule unchanged). User verbatim: "las 'descripciones granulares' son el ultimo punto a refinar, primero quiero que construyas toda la infra y estructura 'grande' o 'pareto 80/20', una vez tenido ese 'esqueleto' yo me encargo de lo personal, granular y explicacion branching." Consequences: T2 closes on structure (a)(b)(d)–(j) approved; positioning voice stays author-owned (spec §4 facts corrected, final wording = author's granular pass); analytics "none" + indexing close under blanket approval (no objection raised). User verbatim: "Te autorizo a todos los T luego de eso, ejecutá." Blanket authorization T3–T10 accepted; chain strategy asked at the T3 boundary per plan; T9 delivers skeleton + raw-material drafts only, voice = author.
- **L16 — Slices cut + chain strategy (2026-10-26).** 5 work-unit commits on `feat/portfolio-site` vs canonical `forgejo/main` (exactly 5 ahead, 59 files, +950/−204 = ~1154 authored lines): `a5a2c3c6` fix(tls) 1-line gateway certRef; `d4415290` feat(certs) cert dnsNames→fyi; `16ee41b9` feat(ddns) updater app+adoption+contract (272+); `e6c197a2` docs(portfolio) T2 spec+plan re-scope (243/20); `1c7689f0` feat(site) Zola skeleton (412, coherent unit, advisory ~400 noted not split). Chain strategy (user delegated the choice — "slicea PRs como creas mas optimo"): **A `stacked-to-main`** — slices are independently reviewable; they land as stacked PRs after human push. The commit hook's "793 commits / 164755 lines vs origin/main" is evaluated and dismissed: `origin` is a backup mirror with stale `main`; canonical is `forgejo/main` (AGENTS.md remotes rule), against which the branch is exactly the 5 slices. Push + PR creation + merge stay human decisions; nothing pushed.
- **L17 — Containerfile refactor (2026-10-26).** Standards scout (`mvpba242`) verdict: NON-COMPLIANT, mechanical. Controlling law: ADR-075 + `docs/conventions/container-build-standard.md` (doctrine, not CI gate — no enforcement job exists). `podman build` engine choice was already correct; fixed: `Dockerfile→Containerfile` + `.dockerignore→.containerignore` (git mv), runtime `USER 65532:65532` + `ENV SERVER_PORT=8080`/`EXPOSE 8080` (upstream SWS runs root:80 — verified via crane config + `--help` SERVER_PORT), build commands canonicalized to `podman build --format oci`, living docs updated (src AGENTS.md lane + app AGENTS.md + README build line + S6 + T3 + content-spec §2.3). Left untouched as append-only history: ADR-074:41, zola-evaluation:93 (known-stale, superseded by ADR-075). Push-host placeholder left for T4's forgejo-registry skill finding (reconcile on its return, not assumed). Rebuild green incl. `--format oci`; T4 steered (targetPort 8080 + re-read Containerfile).
- **L18 — T4 manifests verified, push boundary (2026-10-26).** Writer return verified by parent (all 4 files read): namespace first-external label, dual-listener HTTPRoute (HTTP on merge, HTTPS when U2 secret lands), CNP envoy-only/zero-egress (reliance on ccnp-global-dns-egress confirmed real in-repo), runAs 65532 = image USER, port 8080 consistent, Nano, probes on `/`. Gate: L2/L3 scoped PASS 56 overlays / 292 valid / 0 invalid; secret scan clean; Flux-blindness intact. Known gaps (honest, not hidden): image NEVER pushed → `image.digest` TODO (Flux would ImagePullBackOff — adoption deliberately NOT done); uplink unmeasured; recovery undrilled; no edge rate limiting (SWS has none native; S3 vacuous for static, flood risk owned by README failure statement). Refactor slice committed `2246fd90`; T4 manifests HELD uncommitted until digest lands. Push boundary is HUMAN (registry auth): build+push commands in `apps/portfolio-site/base/helm-release.yaml` comments; human pastes back the digest (public metadata, safe to share) → parent pins digest, adds the adoption line, revalidates, commits the T4 slice. T5+ need the live deployment, so they wait for push→adopt→merge→reconcile.
- **L19 — T4 digest pinned + adopted + sliced (2026-10-26).** Human pushed via `:9443` passthrough; digest `sha256:034c274e…7e35` (shape-validated `^sha256:[0-9a-f]{64}$`, never transcribed blind) pinned in `helm-release.yaml`; adoption line added (`apps/kustomization.yaml:28`); gate L2/L3 PASS 56/296/0. Slice `f712b1df`. Branch now 7 ahead of `forgejo/main` (hook's origin/main warning re-dismissed: backup remote, stale). T4 writes stop here: Flux reconciles only `main`, so T5+ live work starts after human push → PR → merge.
- **L20 — Rebase onto forgejo/main + gate green (2026-10-26).** HEAD was 20 behind; `git rebase forgejo/main` applied 8/8 clean (the 2 flagged files changed in disjoint regions — no conflicts). Post-rebase gate: 51 overlays, 289 valid / 0 invalid. New SHAs (L16's are pre-rebase, superseded): `fd4c5ae4` fix(tls), `ec0f1600` feat(certs), `d9b989a2` feat(ddns), `31052191` docs(T2), `9ca8fbe6` feat(site), `fd2b629b` refactor(build), `cf93ff36` feat(deploy), `95ab8769` docs(L18-L19). Chain A holds: 8 reviewable slices, nothing pushed yet.
- **L21 — External path verified via friend's network (2026-10-26).** Friend on own ISP/wifi (resolver `10.5.11.1`, kilometers away): `nslookup` → `45.239.62.110` ✓; curl :80 and :443 → `Connection refused` after ~2.1s (never timeout). Three independent refused-signals (router UI mappings verified, LAN hairpin refused, external refused ×2) converge: the forward works, nothing listens yet (pod down pre-#145-merge, no cert). A `timeout` would have meant filtering — not observed. AUP read still pending (human). Definitive HTTP 200 waits for pod Running + retest.
- Next step: human merges #145 → verify pod Running → friend retests (expect 503-then-200 progression) → T5 against live.
- **L22 — Edge path exhausted; exposure pivots to Cloudflare Tunnel free + DNS move (2026-10-26).**
  Post-reboot evidence killed the router path: static UI rules persisted AND enabled yet the
  friend retest (static-only, no UPnP) still `refused`/`refused`; UPnP writes the live table
  but traffic never arrives; Status → WAN Information shows the public IP `45.239.62.110`
  on the CORRECT connection (`1_INTERNET_R_VID_100`, Connected, AlwaysOn) — the mapping is
  on the right interface and the box still does not deliver. Device identified via its own
  config header: Huawei HG8245Q2 (GPON ONT, HW B99.A, SW V3R017C10S201) — a class with public,
  unresolved port-forward pain (no hidden toggle; UPnP is the only programmatic interface and
  it was exercised to the max). Firewall-log download yielded a header only (no flow entries);
  no package-filter firewall page exists on this firmware. No IPv6 egress (`api64.ipify.org`
  returned v4). Cluster acquitted with evidence: default-deny CCNP exists but our CNP matches
  real Envoy labels (`app.kubernetes.io/name=cilium-envoy`, kube-system, Running) and is Valid;
  TCP-refused happens before Envoy anyway. Port 7844 probes (TCP+UDP) from default-deny probe
  pods fail — attributed to our own policy (inconclusive for the ISP; deployment ships its own
  egress CNP; true test = tunnel Healthy). Research verdicts (4 parallel scouts, evidence-first):
  rathole NO-FIT (README: needs "a server with a public IP", classic relay, stable v0.5.0 from
  2023 = maintenance mode); frp NO-FIT for now (technically sound — v0.71.1, CVEs patched, GHCR
  pinnable, origin-keeps-cert via HTTPS-vhost/TCP — but frps mandates a public-IP host; kept
  documented for the VPS future); algo NO-FIT (wrong category: personal-VPN deployer on paid VPS,
  every visitor would need a client); Cloudflare Tunnel CONDITIONAL-FIT (free, outbound-only,
  origin keeps LE under Full Strict — BUT bare CNAME at deSEC to `cfargotunnel.com` does NOT
  route; the zone must live on Cloudflare DNS, per docs + failure reports). Headscale/DERP
  considered and rejected as ingress: DERP relays between authenticated tailnet nodes only,
  never anonymous visitors; it cannot remove the public-IP requirement. User verbatim decision:
  "el homelab y el portfolio-site todavia no estan en su 'peak' o 'terminados', asi que, pagar
  5 dolares ahora no es tan worth-it creo yo. El objetivo es tener el trabajo de k8s, asi que,
  porque no usar el cloudflare free? que disadvantages podria tener? privacidad?" Disadvantages
  answered honestly: (1) CF terminates visitor TLS at edge → sees cleartext request metadata —
  acceptable because the site is read-only public content, no forms/login/cookies; re-evaluate if
  that ever changes; (2) vendor dependency (DNS moves, reversible in minutes; Gateway stays as
  fallback); (3) free-tier ToS content clause (portfolio fine); (4) token = full tunnel
  impersonation → Vault/ESO hygiene; (5) availability couples to CF edge (monitored as external
  dependency); (6) egress TCP/UDP 7844 only. T11 created (delegated); human CF-side steps own
  the critical path (account → zone → NS at Porkbun → tunnel → token to Vault).
- **L23 — DNS redesign: zone moves to Cloudflare, desec-io goes standby (2026-10-26).** No new
  ODD round, no new worktree/branch: this is an amendment to the same feature (chain A continues).
  Target map — Porkbun: only the NS change (domain, lock, autorenew untouched); Cloudflare DNS:
  authoritative for `athanor.fyi`, CNAME `portfolio → <tunnel>.cfargotunnel.com` (proxied), apex
  + hub/cv map DEFERRED (L12's map assumed home IP; with no inbound, apex/hub become future
  tunnel hostnames, not A records — not T11 scope); Email: Porkbun forward dies with the NS move
  (same as it would have with deSEC, T2-g) → replaced by Cloudflare Email Routing (free,
  catch-all → Proton) inside T11; deSEC: zone goes inactive after NS move, account kept, zero
  cost lost; DDNS updater: REDUNDANT the moment nothing public points at the home IP — stays
  deployed until cutover is verified, then retired in its own small slice (knowledge preserved);
  `feat/desec-io` lane (U2): STANDBY, not deleted — manifests + Vault entries annotated, never
  removed (reactivation path if DNS ever returns or a second zone needs deSEC). Origin-cert
  decision (T11 owns it): **Cloudflare Origin CA (recommended)** over LE-via-CF-DNS-01 — one
  dashboard issuance, 15-yr validity, zero renewal automation, private key straight to Vault →
  ESO syncs it into the SAME Secret name `athanor-public-wildcard-tls` so the Gateway is
  untouched; Full (Strict) stays green; the direct path was already dead so Origin CA's
  CF-only trust is no loss. Fallback recorded: LE with a new `letsencrypt-cf` ClusterIssuer if
  Origin CA ever becomes unsuitable. Ordering constraint (hard): the ESO-managed Secret must
  exist BEFORE the ACME `certificate-public` object leaves the build — otherwise cert-manager
  fights ESO over the Secret name. Implementation: keep the file, rename out of the build
  (`certificate-public.yaml.standby` + README note), remove from kustomization, verify Gateway
  serves. Execution slices: (i) HUMAN dashboard slice — account, zone, NS, Email Routing,
  tunnel + token to Vault, Origin cert+key to Vault, firewall-log OFF (no PR); (ii) AGENT slice
  on token-landing — ESO ×2, cloudflared Deploy (pinned digest, `--no-autoupdate`, 1 replica),
  CNP egress-only 7844, contract stanzas, standby renames, docs; L2/L3 gates → commit → human
  push/PR/merge; (iii) POST-MERGE verify — tunnel Healthy, dig → edge, friend retest 200+HTML,
  Full Strict green, then updater-retirement slice; T11 closes, T5 unblocks. Hard gate: nothing
  in slice (ii) starts until the token is readable in Vault (ESO cannot sync what is not there).
  Cost guardrail (L23, no auto-cut script — no meter runs on DNS+Tunnel+Email Routing; the generic
  billing disclaimer only bites if a paid product is enabled): (1) account allowlist SSOT in repo
  (DNS + Tunnel + Email Routing ONLY; enabling Workers/R2/Stream/Argo/LB needs a plan amendment);
  (2) human enables CF billing/usage notifications; (3) human glances at Billing monthly.
- **L24 — T11 closed: edge 200 via the real public path (2026-10-27).** Post-merge #176
  (`fix(portfolio): allow tunnel identity to backend on 8080`, tip `b4231da4`), Flux
  `layer-05-apps` reconciled to the merge, then `curl https://portfolio.athanor.fyi/` →
  `HTTP/2 200`, 2412B real HTML in ~50ms. Root cause (proven live, not inferred): Envoy
  enforced the ORIGINAL source identity on the upstream hop, so tunnel traffic (source
  pod `cloudflared`, identity 86212) was denied twice — the tunnel client's own egress
  allowed only 7844+DNS, and the backend ingress allowed only `fromEntities ingress` —
  while host-sourced probes to the same route/backend returned 200. Cloudflare exonerated
  (Security Events: 0 firewall events, every request "Not mitigated", "Served by origin"
  80/80). Fix = 2 additive least-privilege CNP rules (cloudflared egress toEndpoints +
  backend ingress fromEndpoints in a SEPARATE list item — same-rule fromEndpoints+fromEntities
  AND/OR semantics are ambiguous upstream, cilium/cilium#19956). Friend retest stays as
  confirmatory (external-network diversity), not blocking. T11 CLOSED; T5 unblocked.
