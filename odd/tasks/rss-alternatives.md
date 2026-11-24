Status: Active
Lane: docs/rss-alternatives
Base: forgejo/main

## Specs

S1. "2: mobile integration y debería hacer un acceso through headscale vpn server hacia mi mini flux instance en mi pc y incluso debería también tener una native mobile app para rss?"
S2. "https://github.com/jocmp/capyreader encontré esa en github"
S3. "3: FreshRSS https://github.com/FreshRSS/FreshRSS RSSGuard https://github.com/martinrotter/rssguard"
S4. "analizá si cometimos un error al elegir miniflux y si quizas esas son mejores, o no."
S5. "Y crea doics/research de este analisis de "RSS altenraitves""

## Tasks

T1 [x] S1-S5 — Research mobile/VPN access, Capy Reader, FreshRSS and RSSGuard against ADR-141 and the prior RSS selection doc; route: gentle-ai-explore; commit: prior evidence in Log.
T2 [x] S1-S5 — Write `docs/research/rss-alternatives.md` with verdict, ranked options, evidence and unresolved gates; route: parent inline; commit: this slice.
T3 [x] S1-S5 — Add research index row and cross-links, run local gates and open the PR; route: parent inline; commit: this slice.
T4 [ ] S1-S5 — CI, fresh review, merge, post-merge proof and lane cleanup; route: parent inline; commit: n/a.

## Log

L1 (user, verbatim): "mergeá. 2: mobile integration y debería hacer un acceso through headscale vpn server hacia mi mini flux instance en mi pc y incluso debería también tener una native mobile app para rss?
https://github.com/jocmp/capyreader
encontré esa en github
3: FreshRSS https://github.com/FreshRSS/FreshRSS
RSSGuard https://github.com/martinrotter/rssguard

analizá si cometimos un error al elegir miniflux y si quizas esas son mejores, o no. Y crea doics/research de este analisis de "RSS altenraitves""

L2 (research verdict): Miniflux was not the wrong choice. Ranked path: keep Miniflux; add Capy Reader as Android client only if the TLS/API-token path is verified; consider FreshRSS only if multi-user or XPath/query requirements change; treat RSSGuard as a desktop client, not a server replacement. ADR-141's one-user/category model remains valid for one operator.

L3 (mobile/VPN evidence): LAN PC access already works through `miniflux.athanor.local` on the internal gateway with native OIDC. Road-phone access is not proven: Headscale MagicDNS covers `*.ts.athanor.fyi`, Blocky `.local` is LAN-only, split-DNS to tailnet clients is future/gated/not started, the subnet router is planned/not started, there is no Miniflux `.fyi` route, and the Miniflux CNP admits gateway ingress, not tailnet CIDR.

L4 (scope guard): this lane is read-only research plus documentation. It does not enroll devices, change DNS, expose Miniflux publicly, mint credentials, migrate servers or install mobile apps. Any mobile/VPN implementation requires a separate authorized lane.

L5 (T2 evidence): published `docs/research/rss-alternatives.md` with the answer-first verdict, mobile/VPN gap table, Capy Reader/FreshRSS/RSSGuard comparison, reopening triggers, unknowns and a no-mutation checklist. Added the research index row and a pointer from the Miniflux README. No implementation or live change was performed.

L6 (pre-PR gates): `git diff --check` PASS and `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry/tree-drift green). `scripts/check-doc-links.sh` reported 18 pre-existing findings with baseline 0; none named the new `rss-alternatives.md`, so the checker remains SIGNAL, not GATE, and unrelated dead links were not edited here.

L7 (fresh review correction): two trailing-whitespace defects in the verbatim L1 log entry were collapsed before merge. New-doc link check and typo scan stayed clean.
