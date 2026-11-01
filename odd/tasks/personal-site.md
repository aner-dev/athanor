# ODD — Personal brand hub (`athanor.fyi` apex)

## Objective
Stand up a decoupled personal-brand hub at the apex `athanor.fyi`: the creator
home (hero, Start-Here, writing, YouTube, course waitlist) — separate codebase
and pipeline from `portfolio.athanor.fyi` (hiring proof). Long-term: the hub is
the top of the audience funnel; monetization (courses/community) is
demand-gated, never date-gated.

## Why
- The apex `athanor.fyi` has NO DNS record (verified 2026-11-01) — the brand
  root is free. `portfolio.athanor.fyi` serves recruiters; the creator audience
  needs its own home (reference language: dotb.sh hero/cards/CTA,
  mischavandenburg.com Start-Here + public Zettelkasten).
- Owner intent (verbatim, see Log): become a content creator (YouTube), with
  paid K8s/homelab courses as eventual leverage — but a USD 60k/yr engineer
  role wins on risk-adjusted ROI for years 1–3 (see §Course economics). The
  hub + writing + videos ARE the course pipeline: audience first, monetize last.

## Scope
- IN (P0): decoupled static site, apex DNS + TLS, copy of the portfolio
  exposure mold (external-gateway HTTPRoute, Cloudflare-proxied, LE wildcard),
  EN+ES from day one, RSS from day one.
- OUT: portfolio changes (untouched), LMS/course platform (explicitly deferred
  to demand gate G3), newsletter SaaS (RSS only in P0), video embeds (links
  only — zero-third-party promise holds), VPN/infra changes.

## Brand architecture (verified 2026-11-01)
| Surface | Role | Status |
|---|---|---|
| `athanor.fyi` (apex, no record) | Personal hub (this feature) | FREE — build here |
| `portfolio.athanor.fyi` (CF-proxied) | Hiring proof | Live, untouched |
| `vpn.athanor.fyi` (split-horizon) | Headscale | Live, untouched |
| `www.athanor.fyi` | → apex redirect (P0 stretch) | Empty |
| `contact@athanor.fyi` | Brand email (Proton forward) | Exists |

DNS writer (resolved 2026-11-01, portfolio L23 2026-10-26): Cloudflare is
the writer of record (`tofu/cloudflare/`, `prevent_destroy`); deSEC is
STANDBY (account kept, zone inactive — reactivation path only). No DNS
mutation in P0 until apex records are authored in tofu (human apply).

## Course economics (research 2026-11-01, sources in Log)
- **Udemy**: average instructor < USD 3,000/yr; a handful > USD 1M (star
  distribution — you don't get distribution, you bring it). Revenue share
  shrinking (UB pool 15–17.5%). Verdict: lottery ticket, not a plan.
  (teach.udemy.com 2025 kick-off; Class Central; Rietveld/Platform Papers)
- **Skool model** (Mischa: ~862 members, premium tier): USD 99/mo per group +
  ~2.9% + $0.30/txn, keeper keeps ~97%. Math to match USD 60k/yr: ~110
  retained paying members at USD 49/mo. Funnel reality (1–3% list→paying):
  needs ~10–30k YouTube subs + 2–5k email/RSS followers first. Timeline from
  zero: 2–4 years of consistent publishing.
- **Production cost**: 30–50h of work per finished hour of technical video
  (script, record, edit, labs). A 5h flagship = 150–250h + platform + support.
  K8s content rots: minor every ~4 months → ~25%/yr maintenance tax. "Passive"
  is false — support scales with members, churn means selling forever.
- **Bull case (real, sequenced)**: bilingual ES/EN doubles the market (LatAm
  K8s content underserved), homelab proof differentiates vs slideware, and the
  engineer role FEEDS the content (war stories + salary funding the runway).

## Decisions
- **D1 — Courses don't replace salary in the planning horizon.** Role first
  (USD 60k/yr from month 1, zero upfront, compounds credibility); courses as
  phase-3 leverage. Revisit only when gate G3 trips.
- **D2 — No self-hosted LMS, ever as v1.** Payments, auth, video bandwidth,
  DRM: operating a school ≠ operating a cluster. Classroom = rented (Skool
  shape) and only post-G3.
- **D3 — Hub decoupled from portfolio.** Separate site dir + pipeline; recruiter
  ≠ audience; no shared templates beyond the exposure mold.
- **D4 — EN+ES + RSS from day one.** Learned from portfolio i18n retrofit;
  never retrofit again.

## Gates (demand, not dates)
- **G1 (P0→P1)**: apex hub live, TLS green, smoke 200 on `/` + `/es/`.
- **G2 (P1→P2)**: 3+ YouTube videos published; hub links them.
- **G3 (P2→P3)**: waitlist ≥ 200 emails OR repeated "take my money" replies;
  THEN evaluate rented classroom. Until G3, courses stay a waitlist + free writing.

## Execution (P0 run 2026-11-01)
- Route: direct inline (≤2 areas: `src/personal-site/` + `apps/personal-site/`; mold understood in one read batch — no mapping/writer trigger per repo size-routing). SSG decision: **Zola** (pipeline + Containerfile reuse, no components needed).
- Lane: instant/local builds only (`zola build`, `kustomize build`); disposable-full k3d NOT spun (no CNP-structure change beyond portfolio copy; DNS writer unconfirmed → no live mutation). TDD: off (static site; functional checks = build green + smoke 200s).
- DNS: NO mutation in P0 (writer-of-record unconfirmed) — T2 ships manifests only.

## Tasks
### P0 — Apex hub (executed 2026-11-01, direct-inline route)
- [x] **T1 — Scaffold decoupled site.** `src/personal-site/` (Zola 0.23.6, pipeline mold reuse), hero + Start-Here + writing index + video shelf + waitlist stub, ES mirror (`.es.md`), RSS per language. Evidence: `zola build` green (2 pages, 9 sections), smoke 17/17 200s incl. `/es/` + `/es/atom.xml`, og:5 tags on all sampled routes, zero embeds. Commit: `afeb0dbd` (P0 slice).
- [x] **T2 — Exposure via portfolio mold.** `apps/personal-site/` (namespace PSS-restricted, HelmRelease Nano-tier, HTTPRoute apex+www on external-gateway http+websecure, internal preview route, CNP default-deny). Evidence: `kustomize build` base+prod exit 0, `kubectl apply --dry-run=client` 5/5 created, `kubeconform -strict` 5/5 valid vs vendored schemas. NOT shipped: apex DNS (writer-of-record unconfirmed — STOP stands), tunnel + image-automation + registry ESO (human steps, see `apps/personal-site/README.md`), aggregator entry (not adopted). Exposure doc amended with threat sketch (`docs/conventions/website-exposure.md`).
- [x] **T3 — Smoke + close.** See T1/T2 evidence + G1 read below.

### P1–P3 — Gated (planned, not tasked until gates trip)
- P1 YouTube bridge (links-only embeds policy) + FREE community watering hole
  (WhatsApp/Telegram group, or Discord for structured tech chat — $0, day one
  with video #1; this is distribution infra, not classroom infra. The room
  is where G3 signals surface). Entry: G1.
- P2 Course waitlist (static form → email; no backend) — entry: G2.
- P3 Rented classroom evaluation (Skool-shape RFP: fees, data export,
  ES/EN support, AND LATAM payment fit — see constraint below) — entry: G3.
  D2 holds: no self-hosted LMS proposal accepted without overturning D2
  with new evidence.

### Hard constraint: getting paid from Argentina (verified 2026-11-01)
- Stripe does NOT onboard Argentina-based sellers (stripe.com/global). Any
  platform requiring YOUR Stripe (Circle, Mighty, most course plugins) is
  dead on arrival unless routed via a US entity — excluded as default path.
- Merchant-of-Record route works from AR (they are the seller, handle VAT
  abroad, pay out to AR bank): Paddle, Lemon Squeezy, Gumroad, Polar, Dodo,
  Creem (getpaidatlas.com, checked Oct 2026). P3 RFP must require AR payouts
  + LATAM checkout methods (cards + MercadoPago-shape local methods);
  platforms failing this are disqualified regardless of features.
- Full refining (Takenos verdict, middleman explainer, crypto):
  `docs/personal/creator-payments.md`.
- Buyer-side: WhatsApp dominates LATAM attention (~90% of internet users in
  BR; region-wide #1) — free community lives where the pibes already are,
  not where the software is prettiest.
- Buyer-side payment rule: the student NEVER does work to pay. Checkout is
  one MoR page (cards + local methods); no third-party accounts, no KYC, no
  referral hoops as a payment prerequisite — every pre-payment step kills a
  share of conversions. Affiliate plays (e.g. a Takenos/how-to-pay-in-USD
  guide as content) are marketing with transparent disclosure, never gating.

## Risks
- DNS: apex records still to author in `tofu/cloudflare/` (writer confirmed:
  Cloudflare; deSEC standby) — human apply gates G1, no longer a STOP on
  writer identity.
- Scope creep into portfolio redesign — D3; portfolio is read-only for this feature.
- Building P3 early (classroom before audience) — G3 is the circuit breaker.

## Close (P0 run 2026-11-01)
- G1 read: **NOT yet green** — hub builds + manifests validate, but apex is not live (no DNS record, no image pushed, overlay not adopted). G1 needs: writer-of-record confirmed → apex DNS → image push+digest pin → aggregator adoption → tunnel → off-LAN TLS/smoke. Each is a human-gated step (see Needs-your-decision in session close).
- P1–P3 stay gated (G1/G2/G3 untripped). Portfolio untouched (read-only held — `git status` shows zero changes under `src/portfolio-site/` or `apps/portfolio-site/`).

## Log
- L1 (2026-11-01, verbatim): "tengo athanor.fyi, que es mi TLD que compre en
  porkbun, y tambien una headscale vpn server deployed en vpn.athanor.fyi, no
  deberia aprovehcar ese setup para crear el website de mi 'marca personal' a
  largo plazo? voy a ser creador de contenido, subire videos a youtube, y
  tengo que setupear la infra virtual y programacional para mi long-term
  professional & public exposure. Por eso supuse que el website propio seria
  un 'branching strategy unksippable', y ese de omerxx parecia bastante bonito
  para usarlo de reference."
- L2 (2026-11-01, verbatim): "quizá creé cursos! de k8s, homelab y demas,
  crear valor y ofrecerlo, asi que tengo que setupear esa infra en un perosnal
  webiste! parecido o analogo a como tiene mischavandenburg
  https://mischavandenburg.com/ en su kubecraft school y demas (skool)"
- L3 (2026-11-01, verbatim): "dale, armalo. El apartado de analisis sobre
  cursos pagos creation es relevante; creo que con todo el material que tengo
  y el conocimiento mio como dev integrado podría crear cursos pagos y tener
  un 'ingreso pasivo' por decir asi. Bloques de video 'done' que la gente paga
  y usa. O sería mas trabajo y menos ROI que un k8s engineer role de 60k USD
  al año fixed?"
- L4 (2026-11-01): Evidence gathered — apex empty / portfolio CF-proxied /
  vpn split-horizon (dig); portfolio mold = external-gateway + LE wildcard
  (repo grep); dotb.sh = Lovable/Vercel SPA, no public code (curl headers);
  mischavandenburg/blog public (Hugo + Zettelkasten, Start-Here), courses on
  Skool ~862 members premium tier (web_search). Course-economics research:
  Udemy avg <USD 3k/yr + shrinking rev-share; Skool USD 99/mo + ~2.9%+$0.30;
  production 30–50h per finished hour. Verdict recorded in D1 + §Course
  economics.
