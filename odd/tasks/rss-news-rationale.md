# RSS/news rationale and reader selection — SSOT for a lifespan-oriented information layer

The homelab currently has no RSS reader workload, ODD task or ADR, yet Miniflux is already named in ntfy routing and in the bucket taxonomy. This feature records the rationale for the news/information layer as a single source of truth and the evidence-based reader selection that precedes any manifest authoring.

Status: Active. Date: 2026-11-21 (last Status change).
Branch `docs/rss-news-rationale` from `forgejo/main` `ac4cfbb19ed1f3de54c8bc47372b5ae2d5754d51`. Delivery: `single-pr`. Test runner: `none (docs-only; structural checks: scripts/check-odd-plan.sh + markdown link scan)`.
Lane: `L2-L3 local` (docs-only; local markdown checks, no cluster access).

## Problem

There is no canonical document explaining why each homelab deployment exists in terms of professional/life necessities, and no verified decision record for the news/RSS layer. The amine is to avoid choosing a reader by familiarity alone and to avoid an inventory doc that rots.

## Specs

- **S1** User framing, verbatim: "de este home lab es mientras sirve como mi potenciador de carrera y adquisición de trabajo aprender Kubernetes Deeply para ser un ingeniero muy apto en el mercado". Check: the SSOT ties deployment rationale to career/Kubernetes depth, not merely to installed software.
- **S2** User framing, verbatim: "el funcionar como la backbone y estructura principal y más óptima de mi interacción en internet en general y en la vida con respecto al uso de la tecnología potenciado con AI inteligencia artificial". Check: the SSOT explains the information backbone and the optional AI augmentation layer.
- **S3** User framing, verbatim: "debo cubrir necesidades básicas funcionales pensadas lifespan oriented no corto o mediano plazo sino para toda mi vida" and "que ese md markdown file document sirva como single source of truth como rationale y fuente del porqué de cada deploymento del home lab". Check: the markdown file is lifespan-oriented rationale (why), not a duplicate inventory (what).
- **S4** User request, verbatim: "¿Qué opinas de esto? ¿Es correcto? ¿Y estás de acuerdo con crear esa markdown file de professional or life functional gaps o functional necessities? Markdown file." Check: the markdown file exists and answers the conceptual question explicitly.
- **S5** User request, verbatim: "2: miniflux. Hacé obviamente un multi-scouring research de todos los enchain disponibles y un análisis e informe de comparación. Así decidimos cuál es el mejor. Te pasé ese mini flux, porque es el que conozco y el que más escuché, pero no necesariamente tiene que ser si o si era elegido. Eso lo decide el análisis, el informe y el multi-scouring research. Ejecuta eso." Check: the comparison report covers multiple candidates from primary sources and the verdict follows the evidence rather than the name Miniflux.
- **S6** User selection, verbatim: "Ambos docs + INDEX (recomendado)" — "Rationale SSOT + informe RSS con tabla y veredicto Miniflux, más una fila por doc en docs/research/INDEX.md. Lo haría en un worktree docs/ nuevo, no en el checkout principal." Check: two docs plus one INDEX row each, written inside the `docs/` worktree, with the principal checkout untouched.

## Tasks

- T1 [ ] S1-S6 — Open `docs/rss-news-rationale` off `forgejo/main`, set marker, write this feature doc as commit #1. Route: inline. Commit identity: pending.
- T2 [ ] S5-S6 — Write `docs/research/rss-reader-selection.md` with the multi-source comparison table, evidence and verdict. Route: inline. Commit identity: pending.
- T3 [ ] S1-S4, S6 — Write `docs/research/homelab-functional-necessities-rationale.md` and one row per doc in `docs/research/INDEX.md`. Route: inline. Commit identity: pending.
- T4 [ ] S1-S6 — Verify markdown structure/links, `scripts/check-odd-plan.sh`, base integrity, signed commits; mark tasks done with handoff envelopes. Route: inline. Commit identity: pending.

## Log

- L1 (user, verbatim, 2026-11-21): "de este home lab es mientras sirve como mi potenciador de carrera y adquisición de trabajo aprender Kubernetes Deeply para ser un ingeniero muy apto en el mercado en el panorama completo de su intent usage está el funcionar como la backbone y estructura principal y más óptima de mi interacción en internet en general y en la vida con respecto al uso de la tecnología potenciado con AI inteligencia artificial entonces para esto debo cubrir necesidades básicas funcionales pensadas lifespan oriented no corto o mediano plazo sino para toda mi vida y que ese md markdown file document sirva como single source of truth como rationale y fuente del porqué de cada deploymento del home lab y por qué te explico esto ya que este work tree o en realidad esta gentle session que terminará en uno o varios work trees tiene como objetivo cubri todo el apartado de news noticias y he escuchado un concepto llamado RSS que parece ser esa software layer para la optimización de News y noticias el informarse de la información tanto global como local y optimizar eso en todas las variables y ángulos posibles. Filtrado, performance, privacidad, seguridad, etc. ¿Qué opinas de esto? ¿Es correcto? ¿Y estás de acuerdo con crear esa markdown file de professional or life functional gaps o functional necessities? Markdown file.

2: miniflux. Hacé obviamente un multi-scouring research de todos los enchain disponibles y un análisis e informe de comparación. Así decidimos cuál es el mejor. Te pasé ese mini flux, porque es el que conozco y el que más escuché, pero no necesariamente tiene que ser si o si era elegido. Eso lo decide el análisis, el informe y el multi-scouring research. Ejecuta eso." (The same message was delivered twice in the turn; one verbatim copy is retained.)
- L2 (decision, 2026-11-21): The user selected "Ambos docs + INDEX (recomendado)". Evidence-based verdict from the read-only scout: Miniflux is the best default, FreshRSS runner-up, CommaFeed third; RSS is a pull format/protocol, not itself an optimizing software layer. Primary sources used: miniflux.app/docs/configuration.html, miniflux.app/releases/2.3.5.html, freshrss.github.io/FreshRSS/en/admins/09_AccessControl.html, athou.github.io/commafeed/documentation. Repo evidence: no reader deployment/ADR; Miniflux already implicit at infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:56 and docs/adr/047-rustfs-s3-buckets-naming-convention.md:9,17.
- L3 (state, 2026-11-21): Lane created at `/home/aner/workspaces/homelab.docs-rss-news-rationale`; marker `🧭 rss-news-rationale` set; principal checkout left untouched.
