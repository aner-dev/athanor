# T2 — Portfolio site content specification and curation rule

**Status:** SPEC. Gate for T3: no page may be written (T9) and no template work may start
(T3) until the positioning statement (§4) is explicitly approved by the user.
**Language:** all site content in English (S11). The CV is a separate, possibly bilingual
artifact and out of scope here.
**Source:** `odd/tasks/portfolio-site.md` (route map, T2(a)–(j)); corpus verified 2026-10-26.

## 0. Corpus counts correction flag (plan S8/L8 numbers are stale)

The plan's L8 note ("85 ADRs, 43 TILs/postmortems, 29 conventions, 38 guides, 10 apps,
verified at the time of writing") is stale and MUST NOT be quoted on the site:

- `docs/adr/`: **89 numbered records** (`001`–`088` + `095`) plus `INDEX.md` (snapshot
  2026-10-09), `README.md`, `audit-report-2026-10-03.md` (92 files total).
- `docs/til/`: **56 entries** + `README.md` (57 files total).
- The `/` route's "proof bullets with numbers" MUST be generated from a live count at
  build time, never hardcoded from L8.

**TIL-index drift flag — NO DRIFT OBSERVED at spec time.** The handoff suspected
`docs/til/README.md` lists absent `2026-01-31-tofu-apply-prod-tfplan.md` while the
directory holds unlisted `2026-10-18-mise-shim-fallback-chain.md`. Verified 2026-10-26:
the file exists on disk AND the README lists it (line 65). No action taken (flag, do not
fix, per brief). If the drift reappears, fix the index, never the content, and never as
part of site work.

## 1. Route map — FROZEN for T3 (T2-a)

Copied verbatim from the plan's Information architecture table. Normative for T3/T9.
**Freeze note:** T3 builds templates for exactly these routes; any route added, removed,
or renamed after this spec requires a T2 amendment approved before T3 work continues.
Content per route is authored in T9; `/cv` is DEFERRED until the CV artifact exists and is
not part of the first publishable cut (S12).

| Route | Audience | Content | Source | Justifies |
|---|---|---|---|---|
| `/` | Recruiter (30s) | name, target role, 4 proof bullets **with numbers** (live-counted, see §0 — NOT the stale 85/43), CV CTA, availability, both funnels | synthesis | S8 |
| `/cv` | Recruiter | PDF + print-friendly HTML from one source — **DEFERRED**: lands only once the CV artifact exists | CV in YAML | — |
| `/architecture` | Engineer | flagship case study: single-node constraint, 5 Flux layers, zero-trust Cilium, exposure model, secrets, storage + diagrams | ADRs | — |
| `/decisions` | Engineer | the ADR corpus, navigable and searchable | curated ADRs + **T8 API** | T8 |
| `/incidents` | SRE | real postmortems: timeline, impact, root cause, action items | `docs/til/` | — |
| `/projects` | both | 4–5 short cases: CI pipeline, Forgejo+runners, Headscale, the API itself | repo | — |
| `/status` | both | real uptime, SLO, outages **included** | external prober (T6) | T5, T6 |
| `/writing` | Engineer | blog + RSS | TILs + new | — |
| `/about` | both | the real story, what is sought, contact | — | S10 |
| `/colophon` | Engineer | "this site runs on the cluster it describes, with monitoring deliberately outside it" | — | S1, S2 |

First publishable cut (S12): `/`, `/about`, `/architecture`, `/projects`, `/colophon`.
Follow-on: `/decisions`, `/incidents`, `/writing`, `/status`, T8 API. Deferred: `/cv`.

## 2. Allow/deny list for publishing from the ADR/TIL corpus (T2-b)

Principle (S5): the ADR/TIL corpus is content; operational detail around it is not.
Curated content only. Categories below carry real-corpus examples verified 2026-10-26;
shapes are described, values never reproduced.

### 2.1 DENY — never publish (category + file:line, redacted shapes)

1. **Internal IPs/CIDRs** — e.g. Gateway VIP shapes in
   `docs/adr/050-standardize-cilium-gateway-api-exposure-through-load-balancer-services.md:50,164`
   (`.240`/`.241` VIP references); pod/service CIDR discussion in
   `docs/adr/083-*.md:28,32-35`; any `10.x`/`192.168.x` literal anywhere.
   Rule: no IPv4/IPv6 literal, no CIDR block, no "WAN `.240`" style octet.
2. **Internal hostnames/topology** — e.g. `*.athanor.local` / `*.athanor.internal`
   hostnames in `docs/adr/027-*:24,28,30,34-36`; node/LAN layout in `docs/adr/083-*:44,74`;
   per-app internal names in `docs/adr/064-*:17` and
   `docs/conventions/oci-artifact-standard.md:15`; gateway/VIP hostnames in
   `docs/guides/gateway-49297-world-workaround.md:82,131-133`.
   Rule: publish the *pattern* ("split-horizon internal TLD"), never the name.
3. **Version pins** — the full `[tools]` table in `mise.toml` (~30 pinned tools);
   chart/app versions in `docs/adr/085-*:65,104,121,207` and `docs/adr/082-*:23`.
   Rule: versions date the page and fingerprint the stack; describe the *pinning
   practice* (digest pinning, no floating tags), never the number.
4. **Account/tenant identifiers** — no raw IDs of any kind. `.teller.yaml:26-27`
   shows only *shapes* (record path + key names, e.g. a KV path with an `api-token`
   key); shapes may be discussed, values and IDs never.
5. **`*secret*` / `*credential*` / `*key*` paths** — PATHS ONLY, never contents:
   e.g. `apps/forgejo/base/security/external-secret.yaml`,
   `apps/atuin/base/security/external-secret.yaml`,
   `apps/observability/grafana/base/security/external-secret.yaml`,
   `apps/forgejo-runner/base/security/external-secret.yaml`,
   `apps/linkding/base/security/external-secret.yaml`
   (+ further app `external-secret.yaml` paths),
   `infrastructure/controllers/core/security/external-secrets/base/security/cluster-secret-store-openbao.yaml`,
   and the `tests/secrets/live.sh` path shape. Rule: a secret's *existence and
   contract* (one ExternalSecret per responsibility, ADR-088) is publishable; any
   path that resolves to material is described, never quoted.

### 2.2 ALLOW — publishable, curated

1. **Decisions** — outcomes and rationale, vocabulary not paths: e.g. ADR-083's
   capability-based CCNP contract outcome (`083:61-63,70`); ADR-052's S3 egress
   contract decision (`052:34`); the ADR-088/095 contract vocabulary
   (K1 shape / K2 material / K3 projection — names of the *layers*, never the paths).
2. **Tradeoffs and rejected options** — e.g. `052:21-22,37` (why not open egress);
   `083:55,59` (hostNetwork rejected); `085:199` (chart-upgrade blast radius kept
   separate); `072:48`; `064:31`. Rejected-options tables are the strongest
   engineer-signal content on the site.
3. **Postmortem narratives** — timeline/impact/root-cause/action-items with all
   §2.1 material stripped. Approved set:
   `docs/til/2026-02-26-dns-egress-black-hole-postmortem.md` (full — flagship),
   `docs/til/2026-06-24-cilium-mount-propagation-openrc.md:8`,
   `docs/til/2026-10-10-forgejo-runner-declare-403-saga.md`,
   `docs/til/2026-10-11-isp-nat-cgnat-gold-test.md`.
4. **Redacted diagrams** — candidates (re-draw, never screenshot raw UIs):
   `docs/guides/architecture/flux-dependency-graph-mermaid.md:1` (layer graph);
   `docs/guides/homelab-secret-management.md:56-64` (ESO→K8s→OpenBao auth-flow
   mermaid — source of truth for review, no endpoint names);
   `docs/guides/observability-stack.md:23` (scrape-target topology, app names only).
   `/projects` and `/architecture` carry curated, redacted screenshots (Grafana,
   Hubble, Longhorn) instead of exposed UIs — no internal UI is ever published.

### 2.3 Corpus themes (what to mine for T9)

- ADR themes: GitOps/Flux, Cilium/networking, storage/CNPG, S3/RustFS,
  security/secrets, observability, registry/conventions/IaC.
- TIL themes: k8s/Flux, Cilium, storage, secrets/ESO, Forgejo runners, DNS/ISP, tooling.

## 3. Redaction enforcement mechanism (T2-i) — DECIDED

**Build-time subset, no runtime filtering.** A new `src/portfolio-site/` Containerfile step
materializes a curated subset of the repo (allowlisted ADR/TIL/guide excerpts, already
stripped per §2) at image copy time; T8's SQLite FTS5 index is derived FROM that subset.
Nothing downstream of the subset step ever sees the full internal corpus, so there is no
second filter that can diverge, be bypassed, or leak via a query the filter did not
anticipate. Runtime filtering is rejected: two independent enforcement points that can
diverge is exactly the failure this avoids.

**Subset-manifest format — DECIDED: allowlist of paths over denylist regex.**
Rationale in one line: a denylist fails open (every new file is published until someone
writes a rule), an allowlist fails closed (every new file is withheld until someone
curates it), and for a job-seeking homelab a missing page is embarrassment while a leaked
secret is disqualification.

## 4. Honest positioning draft (T2-c) — ⚠️ NEEDS USER APPROVAL

> **DRAFT (facts corrected 2026-10-26 per author; final voice = author's granular pass, deferred):** "I'm Leandro Etcheverry. My first ~9–12 months programming were in data engineering, which I left completely to focus on Kubernetes — this site runs on a single-node K8s homelab I operate myself: the cluster, the pipeline, the monitoring, and the incidents are real and shown honestly, outages included. What I offer is demonstrable capability: I can show you the pipeline, the SLOs, the postmortems, and the recovery paths, not just describe them."
> **Supersedes:** the earlier draft's "data engineer (~6 months)" framing — the author is not a data engineer (plan L15).

**What must NOT be claimed:** any professional DevOps/SRE/Platform tenure or title; any
seniority implication ("senior", "expert", years of infra experience); any suggestion the
homelab is production experience for an employer; any reliability claim the status page
contradicts. Inflation detected in an interview costs the opportunity outright (S10).
**Gate:** T3 does not start until the user explicitly approves this statement or replaces it.

## 5. Identity consistency rule (T2-h) — DECIDED

Printed name everywhere: **Leandro Etcheverry**. Dev handle **@aner / anerleon**
(GitHub) shown alongside with explicit linkage on `/about`. **`athanor` names the
platform built, never the person** (plan T2-h/L12). Site, LinkedIn, and GitHub MUST agree;
verification practice treats unexplained mismatches as friction. No anonymous, pseudonymous,
or handle-only presentation on any page.

## 6. Social metadata (T2-d) — DECIDED

Open Graph tags **per page** plus canonical URLs, because a LinkedIn link without a
preview does not get clicked. Per-page: `og:title`, `og:description`, `og:url`
(canonical), `og:type`, one shared `og:image`. Canonical base: `https://portfolio.athanor.fyi`.
T9 MUST fail its link check if any route in §1 lacks OG tags or a canonical URL.

## 7. Analytics decision (T2-e) — DECIDED, owner + fallback

**Decision: none at all (no analytics ship in the first cut).**
Rationale: no analytics/budget/social precedent exists in the repo (all three are NONE —
decided fresh here); the site is a conversion asset for a reader who already arrived, not
a discovery channel, so visitor counts change no decision; and a cookie-free,
self-hosted option (GoatCounter) is real but adds an operated component to a plan whose
stated failure mode is building platform instead of portfolio (L8).
**Owner:** the author. **Revisit condition:** add self-hosted GoatCounter only after the
first cut is public AND a concrete question exists that only visit data can answer.
If the user declines "none", the fallback is GoatCounter (self-hosted, cookie-free,
no third-party script) — never a cookie/tracking provider (rejected by S3's no-PII rule).

## 8. Performance/accessibility budget (T2-f) — ACCEPTANCE CRITERION

**Lighthouse 100 (performance, accessibility, best practices, SEO) on every route in §1,
measured at T3 image build and re-checked in T9's link-check pass.** Not a nice-to-have:
a portfolio that scores 92 on accessibility undermines the operability claim it exists to
make. Failure blocks the slice it is measured in. Residential-uplink physics (T4 measures
real uplink upload; p95 is decided by it) constrains TTFB claims — the budget is measured
locally against the built image, and the status page reports the real number.

## 9. Contact vehicle (T2-g) — DECIDED + replan recorded

`contact@athanor.fyi` forward to direct Proton exists, but it **dies on NS delegation to
deSEC** — mail needs a post-delegation replan (recorded debt, NOT a T2 blocker). The
vehicle MUST be a managed provider or registrar forwarding, never a dynamic-DNS hostname
(`*.dedyn.io` and free DDNS carry poor aggregate infrastructure reputation), with the
mail path independent of the site's hosting IP. T9 MUST NOT publish a contact address
until the post-delegation replan lands; `/about` ships with the replan's address.

## 10. Indexing decision (T2-j) — DECIDED

**Indexable for the author's name; not optimized for keyword discovery.**
`robots.txt` allows crawling, `sitemap.xml` + canonicals ship per §6, but no keyword SEO
work is scheduled — per the conversion-asset-not-discovery note, OG tags and clear
identity outrank keyword SEO and SEO is not worth optimizing for. Whether the site should
be findable when someone searches the author's name (yes) is a different question from
ranking for "DevOps" (not a goal), and this split drives the metadata: name-forward
titles, no keyword stuffing.

## 11. Items explicitly left to user approval

1. **Positioning statement (§4)** — approve verbatim or replace; T3 blocked until closed.
2. **Analytics (§7)** — "none at all" is the recommendation; if declined, GoatCounter is
   pre-approved as fallback, no second spec needed.
3. **Contact replan (§9)** — post-delegation vehicle choice is debt owed before T9 closes.
