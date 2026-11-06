# feat/l7-testing — Gateway L7 traffic pipeline (sub-rama de testing infra)

Status: Active — Date: 2026-11-06
Branch `feat/l7-testing` (private, base `forgejo/main@799f571b`)

## Objective

Sub-rama `gateway L7 traffic pipeline` de la testing infra del homelab:
probar todos los HTTPS del Gateway/Envoy. Nace del arco Gateway 503/5s
(mark clobber, PR #308): esa clase de falla es invisible para el pipeline
actual (L1-L4 + dry-run no miden comportamiento).

## Why

`rg 'kind: (Gateway|HTTPRoute|TCPRoute)'` → 29 archivos, cero tests L7
(`rg -l -i 'gateway|envoy|https|synsack' tests/` solo hits incidentales).
`scripts/diag-gateway-synsack.sh` es instrumento manual, no harness.
La guía de testing deja las filas L6 en `planned` y el substitute pre-merge
no mide comportamiento. La racionalización ODD vive en la sesión anterior;
los cambios viven acá.

## Scope

- In: inventario Gateway completo (routes + backendRefs + TLS), `backends
  hierarchy reference.md`, lane verdict, pipeline L7 (diseño + implement),
  mirror Engram.
- Out: tocar Gateways/routes/backends productivos (solo lectura hasta que el
  pipeline lo exija); pushear (decisión humana); merge (humano); postear a
  upstream.

## Specs

- **S1** (operator): "tenemos un testing infra para testear todos los https del gateway envoy?"
- **S2** (operator): "desde este issue me gustaria mejorar lo mas posible la 'testing infrastrcutre' del homelab, y espeicifcamente usar este worktree para la 'gateway L7 traffic pipeline' sub-rama de esa 'testing ingra' ."
- **S3** (operator): "tenia pensado racionalizar el ODD aca pero crear un nuevo 'wts -c feat/l7-testing --base forgejo/main' para los actual changes."
- **S4** (operator): "estas de acuerdo? que informacion necesitariamos recolectar y 'curar' primero? mi config y contexto personal y del repo? explorers en internet?"
- **S5** (operator): "podes analizar todos los HTTPRoute backends y crear una 'backends hierarchy reference.md' con el rationale de jerarquia?"
- **S6** (operator): "no leo nada de TLS mode route. falta solo eso y podes crear el 'wt switch --create' y odd commit?"

## Lane

A) pre-merge en k3d (lane `disposable-full`, repro 503/5s) — decidido por el
operador 2026-11-06. Gap conocido: k3d no tiene Tailscale → inyectar
`src_valid_mark=1` + sockets transparentes a mano. B) queda como slice 2.

## Tasks

- [x] T1 (track): este documento + worktree (commit #1).
- [x] T2 (inventory 100%): 2 Gateways `Terminate` (external
  `athanor-public-wildcard-tls`, internal `athanor-internal-wildcard-tls`).
  Attach: todo a internal-gateway/websecure SALVO `personal-external`,
  `headscale-external`, `portfolio-external` → external-gateway. TCP:
  ntfy-ui → internal/ntfy-tls:9444 → `ntfy:8443`; forgejo-ssh → internal
  (`:2222`) → `forgejo-forgejo-ssh:2222`. Backends (host → svc:port):
  forgejo+registry → `forgejo-forgejo-http:3000`; grafana →
  `grafana-grafana:80`; flux → `flux-system-flux-operator:9080`;
  longhorn → `longhorn-frontend:80`; bao → `openbao-openbao:8200`;
  hubble → `hubble-ui:80`; ntfy → `ntfy:8080`; linkding → `linkding:9090`;
  blocky(+ui) → `blocky:4000`; rustfs → `rustfs-console:9001`;
  vm → `vmsingle-athanor-metrics-db:8428` + `vmagent-vmagent:8429`;
  atuin → `atuin:8888`; headscale → `headscale:8080`;
  headplane → `headplane-headplane:3000`; portfolio/personal-site →
  `*:8080` (ambas gateways). Evidencia: `rg kind: Gateway|HTTPRoute|TCPRoute` (29 files).
- [x] T3 (coord): veredicto SIBLING, no stack. `feat/testing` (`9c05a52b`)
  es lane docs-only que construye `docs/testing/**` (doctrina: validation,
  disposable-k3d, post-reconcile, security-cadence). Cero overlap de
  archivos con este track (`docs/guides/` + scripts/tests). T6 consume su
  `disposable-k3d.md` como input de lane; coordinación = leerlo, no mergear
  tracks.
- [ ] T4 (lane): cerrar A/B/C con el operador. BLOQUEA T6.
- [ ] T5 (hierarchy-ref): `backends hierarchy reference.md` en `docs/guides/`
  (decisión agente vs `docs/README.md`: es reference descriptiva, no norma;
  promoción a `conventions/` solo si un gate la enforcea algún día; sin
  `docs/<dir>` nuevo — `guides/` ya cubre references). No se halló doc "flux
  orchestration layers" con ese nombre — citar pendiente del operador.
- [ ] T6 (pipeline): diseñar + implementar según lane.
- [x] T7 (memory): recall hecho. Constraints para T6: obs 1410 — paging
  futuro = node-watcher o scrape Envoy `:9964`, NUNCA blackbox VIP probe
  (arquitecturalmente ciega al L7). Precaución: obs 1420 — runner CI con
  flakiness reciente (:443 timeouts); la sesión fresca verifica salud del
  runner antes de apoyarse en CI.
- [ ] T8 (skill-gap, este track): regla naming-authority ya aplicada
  (`branch-worktree-naming.md` + `AGENTS.md`); queda como evidencia, no
  re-trabajar.

## Log

L1: 2026-11-06 — "ok, listos para el 'wt remove'? tenemos un testing infra para testear todos los https del gateway envoy? desde este issue me gustaria mejorar lo mas posible la 'testing infrastrcutre' del homelab, y espeicifcamente usar este worktree para la 'gateway L7 traffic pipeline' sub-rama de esa 'testing ingra' ."
L2: 2026-11-06 — Sesión anterior: acuerdo con split (racionalizar allá, cambios acá), nombre propuesto `test/gateway-l7-pipeline` vs `feat/l7-testing` del operador (sin cerrar), A/B/C abierta. Worktree creado `wt switch --create feat/l7-testing --base forgejo/main` (private, base `799f571b` post-#308). TLS verificado en listeners (Terminate ambos), no en routes — el operador tenía razón.
L3: 2026-11-06 — Operador: P1=A, P2+P3 decisión agente. P2: `docs/guides/` (ver arriba). P3: se KEEPEA `feat/l7-testing` — renombrar post-creación desyncroniza dir worktrunk (`wt remove` es humano-only, no puedo recrear); el fix real es que el agente proponga el nombre ANTES de crear (skill ya enmendada). Rama sigue private, sin pushear.
L4: 2026-11-06 — T2/T3/T7 curación pre-ejecución cerrada en esta sesión (lecturas + rg, sin writes fuera del doc). T5/T6 quedan para sesión fresca como se acordó.
