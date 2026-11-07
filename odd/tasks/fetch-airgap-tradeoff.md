# feat/fetch-observation — air-gap + tradeoff Brave (follow-up)

Status: Active. Branch: `feat/fetch-observation` (stacked on `feat/fetch-resilience`, parent-first).
Lane: workstation podman + docs. No Flux, no k3d. Push/PR/merge humanos.

## Specs (verbatim operador)

- S1: "basicamente, la software infrastructure necesaria para un web AI scraping de forma local y sin rate limiting."
- S2: "pero, perdemos advantages vs pagar un brave API search pago e.g.? velocidad, performance, disponibility, etc."
- S3: "la documnetaicon tiene que responder eso."
- S4: "prefiero SIEMPRE 'air-gappear' container images en forgejo selfhosted registry. Asi que, no es mejor ejecutar el pipeline para pasar de 'ghcr.io' al registry local de forgejo? hagamoslo."

## Tasks

- [ ] T1 (S2+S3): tradeoff local vs Brave pago en `docs/research/agentic-fetch-resilience.md` — velocidad, performance, disponibilidad, costo, privacidad. Sin inventar números Brave; marcar gaps y qué mide T-OBS.
- [ ] T2 (S4): air-gap `crw` + `searxng` a `registry.athanor.local/athanor/<name>` — crear `mirrors/configs/upstream.yaml` (v1, artifacts semver+limit per oci-mirror-standard), `crane/podman copy` preservando digest, cambiar `Image=` en `containers/fetch-stack/*.container` a registry local con digest, nunca `:latest`.
- [ ] T3 (checks): `crane digest`/`podman manifest inspect` del registry local = mismo digest upstream; `rg :latest` vacío; `smoke.sh` verde; `check-base-integrity.sh --base forgejo/main --all` PASS; firmas G + Signed-off-by.

## Log

L1: 2026-11-07 — pedido doble del operador (S1-S4 verbatim). Doc creado como slice de fetch-observation, no rama nueva.
L2: 2026-11-07 — air-gap ejecutado con PAT existente (write:package): crane copy ghcr.io/fastcrw/crw@sha256:21d9… → registry.athanor.local/athanor/crw:21d9f9d4+latest y docker.io/searxng/searxng@sha256:ffad… → registry.athanor.local/athanor/searxng:ffad724a+latest, digests idénticos verificados; quadlets flipeados a registry local con mismo digest, nunca :latest; upstream.yaml creado; tradeoff local-vs-Brave en research doc:90; smoke GREEN (11 MB / 148 MB), base-integrity PASS.
L3: 2026-11-07 — reinicio a registry local cerrado: crw recreado directo OK; searxng viejo quedó stopping (runtime crun missing) y se soltó con kill humano al PID huérfano + rm -f ya exited + run desde tag :ffad724a (digest largo se wrapeaba al pegar); smoke final GREEN exit 0 (healthz 200, search OK, scrape OK, rss 11.56 MB / 149.9 MB bajo 2g). Aprendizajes: smoke.sh imprime GREEN aunque caiga L3 (set -e no frena en &&); `podman rm --storage` no existe en 6.1.4; reinstalar crun sin recargar el daemon rootful no alcanza.
