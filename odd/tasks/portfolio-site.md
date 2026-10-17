# ODD: feat/portfolio-site — Public portfolio site (career-signal workload)

**Objective:** ship a public, self-hosted portfolio that maximizes DevOps/SRE/Platform
hiring signal. Three layers: a static content site (Zola) reconciled by Flux, an
operability layer whose monitoring does NOT share fate with the cluster, and one small
read-only FastAPI service as an operated subject.
**Hostname:** `portfolio.athanor.dedyn.io` — a record inside the existing `athanor.dedyn.io`
zone, covered by the existing `*.athanor.dedyn.io` wildcard certificate. Zero cost path,
decided 2026-10-17 (see L7).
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
  first-party apps: `src/<app>/` with nested `AGENTS.md`, `Dockerfile`, tests, operator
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
- **S10 (honest positioning).** The author is a career-changer with ~6 months of professional
  data-engineering experience and no professional DevOps/SRE tenure. The site must not imply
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
  editing, comments, cookie analytics; a paid custom domain (deferred, see L7).

## Deployment Intent

- Stateless? yes (no PVC, no backup; content is files baked into the image)
- Data source? new-empty (ADR/TIL corpus is read from a build-time copy, not runtime state)
- Canonical data? none (site: no datastore; status-api: sqlite read-only index rebuilt from repo content)
- Exposure? external — `portfolio.athanor.dedyn.io`, public read-only
- Core intent (one line)? Public portfolio proving DevOps/SRE/Platform operability, self-hosted on the cluster, with monitoring deliberately deployed outside it.

## Information architecture

The route map is normative for T3/T9. It also states which page justifies which component.

| Route | Audience | Content | Source | Justifies |
|---|---|---|---|---|
| `/` | Recruiter (30s) | name, target role, 4 proof bullets **with numbers** (85 ADRs, 43 TILs, 10 apps, single node), CV CTA, availability, both funnels | synthesis | S8 |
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
  verifiable until this lands. Sub-decisions are FIXED: hostname
  `portfolio.athanor.dedyn.io`, zero-cost path, existing `*.athanor.dedyn.io` wildcard cert.
  (a) TLS secret mismatch — `infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml:45`
  references `athanor-external-wildcard-tls`, but
  `infrastructure/controllers/core/security/cert-manager/base/security/certificates/certificate-public.yaml:7`
  creates `athanor-public-wildcard-tls`. Pick the authoritative name AFTER checking for other
  consumers of either string; do not rename blind.
  (b) Confirm the external perimeter is closed — no namespace carries `athanor.io/gateway: external`
  and the Gateway's `allowedRoutes` uses a strict namespace Selector. Confirm this is the intended
  starting state before opening it in T4.
  (c) Confirm `athanor.dedyn.io` is in the deSEC account. Evidence already in-repo:
  `infrastructure/.../issuers/cluster-issuer-desec-io.yaml` selects `dnsZones: ["dedyn.io"]`
  with a `desec-api-token` secret. Verify the zone exists rather than assuming.
  (d) Add an `A` record `portfolio` inside that zone pointing at the public IP. The IP is
  dynamic — a DDNS updater is required and is part of this task, not an afterthought.
  (e) USER-EXECUTED, documented only: verify reachability from outside. Detect CGNAT by
  comparing the router WAN IP against an external IP lookup (100.64.0.0/10 or RFC1918 plus a
  differing public IP means CGNAT). Test whether the ISP blocks inbound 80/443. Read the ISP
  acceptable-use policy — residential plans often prohibit running servers.
  Checks: `Certificate` Ready=True; secret present in `kube-system`; Gateway listener
  Programmed; `dig` resolves the new name; HTTPS from an external network returns the expected
  certificate; L2 render + L3 schema green; blockers closed with evidence or the residual gap
  written down explicitly.

- [ ] **T2 — Content specification and curation rule.** Route: delegated (writer trigger).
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
  or registrar forwarding, with the mail path independent of the site's hosting IP; (h) the
  **identity consistency rule** — the public handle and the legal name must appear consistently
  across the site, LinkedIn and GitHub, because verification practice treats unexplained
  mismatches as friction; (i) the **redaction enforcement mechanism** — decide WHERE the allow/deny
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

- [ ] **T3 — `src/portfolio-site`: Zola source + image.** Route: delegated (writer trigger).
  Needs T2. Generator rationale: L3 + L6 (Zola over Hugo/Astro; sourced report
  `docs/research/zola-evaluation.md`). Multi-stage Dockerfile with the Zola release binary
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

- [ ] **T4 — `apps/portfolio-site`: deploy + external exposure.** Route: delegated. Load
  skills `helmrelease-baseline`, `namespace-contract`, `internal-app-exposure` (adapt for the
  external axis), `design-cilium-policy`. HelmRelease/Deployment + Service + HTTPRoute on the
  external gateway for `portfolio.athanor.dedyn.io`; namespace gets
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
  the site.

- [ ] **T10 — Public-surface security review.** Route: delegated to `athanor-reviewer`
  (read-only). Adversarial pass over everything now reachable from the internet, against S3,
  S5 and T2's deny list.
  Checks: each item carries evidence, not assertion — read-only confirmed, no PII, no secrets,
  no internal topology in output, no denied item published, rate limits verified, CNP
  reviewed, ADR-074 exit contract met.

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
| **Total** | **~1380** |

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
- Next step: T1 (unblock and verify the public path), after the human creates the
  `feat/portfolio-site` worktree. Chain strategy decision due at the T3 boundary.
