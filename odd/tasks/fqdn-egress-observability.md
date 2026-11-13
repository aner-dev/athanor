# fqdn-egress-observability — alertar el silencio del proxy DNS (VMRule + dashboard + canario), validado en k3d

Construir observabilidad sobre el path L7 inferido: si el proxy DNS deja de
ver tráfico con `toFQDNs` cargados, el cluster debe gritarlo solo, no esperar
un humano leyendo `monitor`. Desarrollo en worktree propio + validación en
cluster k3d descartable, en paralelo con el lane host-debug (superficies
disjuntas, cero mutación compartida).

Status: Active. Date: 2026-11-13 (last Status Date).

Branch TBD (la crea quien ejecuta, `wt switch -c <type>/<slug> --base forgejo/main`; no coincide con `fix/cilium-fqdn-dns-rule` ni con ramas docs ya mergeadas). Delivery: `ask-on-risk`. Test runner: `k3d-local-dev` loop (create → bootstrap desde la rama → apply → validate → destroy) + gates del repo; sin runner unitario (manifiestos). Lane: `disposable-full` (k3d valida construcción y aplicabilidad, NO eficacia de detección: el k3d no reproduce el redirect roto del nodo; la prueba de detección es el rojo post-merge sobre el incidente abierto).

## Problem

Todo lo inferido (redirect ausente, caché vacía, `received=0`) se midió a mano
y tarde. Sin alertas, el próximo drenaje de caché FQDN vuelve a descubrirse
por un humano mirando logs. Matiz de diseño que condiciona todo: con
`policyDenyResponse: icmp` los DROPPED de hubble NO ven esta clase de falla;
la observabilidad debe basarse en métricas del agente (`policy_l7`,
`identity_label_sources`, estado del cron), no en flows.

## Specs

- **S1** "la medicion del path L7 envoy para sacar metricas exactas y reales/empiricas" — Check: las 3 señales usan métricas que ya emite el agente (`cilium_policy_l7_total{proxy_type="fqdn"}`, `cilium_fqdn_selectors`, `cilium_identity_label_sources{source="fqdn"}`), sin inventar instrumentación.
- **S2** Señales: (1) `received==0` con selectores presentes >15 min = redirect ausente; (2) caída de identidades `source=fqdn` = caché drenada; (3) CronJob canario cada 5 min (`getent` + `curl` a FQDN permitido por CNP propia con `rules.dns` estilo renovate) que prueba resolución punta a punta. Check: cada señal referencia su métrica y su umbral; nada basado en hubble DROPPED.
- **S3** Autoría por skill dueña: `.agents/skills/alerts-pipeline/SKILL.md` (VMRule + dashboard + topic ntfy end-to-end) y validación por `.agents/skills/k3d-local-dev/SKILL.md`. Check: leer ambas skills primero; no duplicar su procedimiento acá.
- **S4** Paralelo seguro con host-debug: "tirar un worktree de obserability en un K3D cluster paralelo al host debug". Check: worktree y ramas disjuntas del lane host; el k3d es descartable y no toca live; la única coordinación es no mergear a main sin avisar al otro lane (convención single-writer es para live, igual avisar).
- **S5** Rojo post-merge esperado y documentado: al mergear con el incidente abierto, el canario y la señal 1 deben ponerse en rojo INMEDIATAMENTE (eso prueba detección, no es regresión); verde cuando L2 se cierre. Check: el body del PR lo declara para que ningún revisor entre en pánico.

## Tasks

- T1 [ ] S3 — Leer `alerts-pipeline/SKILL.md` + `k3d-local-dev/SKILL.md`; inventariar dónde viven hoy las VMRule/dashboard de plataforma y qué nombre/formato usan. Route: inline (quien ejecuta).
- T2 [ ] S1, S2 — VMRule(s) señales 1–2 + filas de dashboard. Route: inline (pequeño); writer solo si el diff supera lo trivial.
- T3 [ ] S2 — CronJob canario con su CNP propia (`rules.dns` estilo renovate: self-contained, no depende del fix global). Route: inline junto a T2.
- T4 [ ] S3 — Loop k3d-local-dev completo (create → bootstrap rama → apply → validate → destroy). Route: lane de la skill (house-owned).
- T5 [ ] S4, S5 — PR con rojo-esperado declarado; post-merge watch (canario en rojo = detección probada). Route: inline; merge humano.

## Log

- L1 (user, verbatim, 2026-11-13): "2: no debriamos crear una obsrevability sobre todo lo que inferis? la medicion del path L7 envoy para sacar metricas exactas y reales/empiricas? que mas?"
- L2 (user, verbatim, 2026-11-13): "ok, entonces debemos tirar un worktree de obserability en un K3D cluster paralelo al host debug? tenes toda la info suficiente para crear ese ODD asi lo ejecuto? o entendí mal?"
- L3 (decision, 2026-11-13): Entendiste bien con un matiz: k3d valida construcción y aplicabilidad, NO eficacia de detección (el k3d no reproduce el redirect roto del nodo único). La prueba de detección es el rojo post-merge sobre el incidente abierto — documentado en S5 para que no se lea como regresión.
