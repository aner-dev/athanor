---
name: arr-stack-agentic-skills
description: >
  Trigger: arr-stack, media plane, plano de medios, radarr, sonarr, lidarr,
  prowlarr, qbittorrent, gluetun, komga, jellyfin, navidrome, romm, books,
  literature, literatura, libros, audiobooks, qué skill uso para esto.
  Router del arr-stack: dado un pedido sobre el plano de medios dice qué skill
  o guía posee el WHAT y cuál el HOW, y nombra la frontera entre ellas.
  Referencia, nunca copia. Sin MATERIAL secreto.
license: Apache-2.0
---

# Arr-stack agentic skills (router)

Scope: homelab repo only. Esta skill **no** enseña el arr-stack: dice a quién preguntarle.
Si te encontrás escribiendo doctrina acá, el párrafo pertenece a una guía o a una skill de
lane: movelo y dejá el puntero. Es el mismo contrato de `AGENTS.md` — el SSOT de handoff se
referencia, no se copia.

## Cómo se usa (tres pasos, en orden)

1. **Ubicá el rung** en la escalera de abajo. El rung decide el dueño grueso.
2. **Separá WHAT de HOW**: qué debe ser (diseño, decidido) vs cómo se escribe (authoring,
   convenciones de archivo). Son dueños distintos y casi siempre están en documentos distintos.
3. **Leé solo los dueños de la fila**, no la familia entera. Si dos filas aplican, leé las dos y
   respetá la frontera declarada en cada una.

Lo que esta skill nunca hace: decidir un veredicto, autorar un manifiesto, ni reemplazar al
dueño cuando el dueño ya existe.

## La escalera, una vez

`L0` invariantes → `L1` plano torrent → `L2` indexers → `L3a` films/series → `L3b` music →
`L3c` games → `L4` consumers.

SSOT de la escalera y de cada rung: `docs/guides/arr-stack-standards.md`. Acá va solo el mapa
para rutear, sin las reglas.

- **`L0`** es transversal: un solo claim, identidad `568:568`, una sola namespace, lifecycle.
  Todo lo de arriba se rompe si L0 está mal, así que se lee primero.
- **`L3c` es juegos**, no literatura: el writer único es el gestor DAT y RomM lee.
- **`L4`** son los consumers (Jellyfin, Navidrome, Komga, RomM) y su exposición.

### No existe un rung para literatura

`books` y `audiobooks` son **nombres reservados, sin montar** en el layout canónico
(`docs/guides/arr-stack-topology.md`): no hay contrato de adquisición, no hay indexer de libros
en Prowlarr, no hay reader con precedente. Readarr — el rung que llenaba ese hueco — está
archivado upstream.

Consecuencia operativa, sin excepciones: **una tarea de libros es terreno sin autor y no se
rutea como si una lane existiera.** No invoques `arr-movies-series` "porque es un `*arr`", no
copies el molde de música a ciegas, y no escribas `media/books` como si estuviera activo. El
trabajo de esa pata vive en `odd/tasks/literature-realm.md`, y el rung lo agrega su slice
`pilot/chaptarr` — no esta skill.

## Tabla de dispatch

Una fila por pedido. "Dueño" es el archivo que hay que leer; la columna de frontera dice qué
**no** trae ese dueño para que no se le pida de más.

### Lanes

| Pedido | Rung | Dueño (WHAT) | Frontera |
|---|---|---|---|
| ¿Cómo está armado el stack, qué invariantes no se redeciden? | L0 | `docs/guides/arr-stack-standards.md` | Diseño, no autoría: los `values` son de `app-template-workload` |
| ¿Quién monta qué, en qué modo, con qué path? | L0 | `docs/guides/arr-stack-topology.md` | Fija el layout y el mount contract; no elige clase ni backup |
| ¿Qué clase de storage, qué se snapshotea, qué va a S3? | L0 | `docs/guides/arr-stack-storage-strategy.md` | Decide la estrategia; la autoría del PVC y del RecurringJob es de `storage` |
| Plano torrent: gluetun, qBit, kill-switch, port-forward | L1 | `.agents/skills/torrent-plane/SKILL.md` | No decide indexers, perfiles ni naming |
| Indexers: sync, niveles, qué provider se admite | L2 | `.agents/skills/arr-movies-series/SKILL.md` (slice L2) + `docs/guides/torrent-provider-criteria.md` | La compuerta de admisión es el criterio de providers, no la skill: un provider sin `coverage-gap` no entra |
| Pelis y series: naming, quality/CF, config-as-code, metadata egress | L3a | `.agents/skills/arr-movies-series/SKILL.md` | No toca música ni juegos; el proxy plane está ahí, no en L1 |
| Música: Lidarr, tag-writer, Navidrome | L3b | `.agents/skills/arr-music/SKILL.md` | No resuelve adquisición ni el reader de otra pata |
| Juegos: DAT, RomM, corpus verificable | L3c | `.agents/skills/arr-games/SKILL.md` | El *para qué* es `docs/guides/arr-stack-intent.md`; el research, `docs/research/videogames-lane.md` |
| Consumers y exposición (Tailnet, HTTPRoute interna) | L4 | `docs/guides/arr-stack-standards.md` §L4 + `docs/conventions/website-exposure.md` | La exposición pública es de la convención; el ingreso y la política, de `design-cilium-policy` |
| Libros, literatura, audiobooks | — | **Nadie.** `odd/tasks/literature-realm.md` describe el hueco | No hay lane: ver §No existe un rung para literatura |
| ¿Esta lane debe existir? ¿Para qué? | — | `docs/guides/arr-stack-intent.md` | El propósito manda sobre las otras guías; no autoriza adquisición |

### Concerns transversales

| Pedido | Dueño | Frontera |
|---|---|---|
| ¿Qué construir antes de escribir YAML? | `.agents/skills/workload-decision-review/SKILL.md` | Emite veredictos; no autora nada |
| ¿Chart vendorizado o app-template? | `docs/adr/113-chart-vehicle-default.md` + `.agents/skills/helmrelease-baseline/SKILL.md` | El envelope (chartRef, pin, CRD policy) es de `helmrelease-baseline`; los `values`, de la fila siguiente |
| ¿Cómo se escriben los `values` de una app sin chart? | `.agents/skills/app-template-workload/SKILL.md` | Subset de claves de app-template; no decide storage ni red |
| ¿Clase de PVC, sizing, lane de backup, RecurringJob? | `.agents/skills/storage/SKILL.md` | Autoría HOW; el WHAT de storage es `docs/guides/storage-management.md` |
| ¿CNP, selectores, egress, toFQDNs? | `.agents/skills/design-cilium-policy/SKILL.md` | Molde de la familia de medios: CNP standalone, `fromEntities: [ingress]`; no extiende `world` |
| ¿Qué labels lleva el namespace `media`? | `docs/guides/namespace-label-contract.md` | La guía es la cara corta; la skill `namespace-contract` (`.opencode/skills/namespace-contract/SKILL.md`) posee el HOW — ver §Los dos stores |
| ¿Puede reconciliar esto? ¿GO / NO-GO? | `.agents/skills/pre-deployment-audit/SKILL.md` | Corre sobre lo ya autorado y agrega el veredicto por gate; no arregla |
| ¿Está observado este workload? | `.agents/skills/observability-audit/SKILL.md` | Las apps de medios no suelen exponer `/metrics`: la ausencia se declara, no se inventa un scrape |
| ¿El plano de métricas está mintiendo (target DOWN, regla muda)? | `.agents/skills/observability/SKILL.md` y `.agents/skills/observability-query/SKILL.md` | Las dos cargadas; `victoriametrics-ops` (`.opencode/skills/victoriametrics-ops/SKILL.md`) cubre el HOW del plano y también se carga — ver §Los dos stores |
| ¿Dónde vive el secreto de la app? | `.agents/skills/bao-operator/SKILL.md` + `docs/conventions/external-secrets-contract.md` | Nombres y refs, nunca valores; SOPS jamás bajo `apps/` |
| ¿Se valida antes del merge sin tocar el cluster vivo? | `.agents/skills/k3d-local-dev/SKILL.md` | Ciclo desechable; el cluster vivo sigue siendo de un solo writer |

## El contrato de un solo claim (el invariante que más se viola)

Un solo claim `qbittorrent-data` en la namespace `media`, y **el modo de montarlo depende del
rol, no del gusto**:

- **Writers** (*arr, qBit, gestor DAT) montan `/data` **entero, sin `subPath`**.
- **Readers** (Jellyfin, Navidrome, Komga, RomM) montan solo su subárbol, con `subPath` +
  `readOnly: true`.

Por qué: un `subPath` es otra vista del filesystem, así que `link(2)` entre
`torrents/complete` y `media/<kind>` devuelve `EXDEV`, el import se degrada a copia 2× y el
torrent sembrado queda huérfano — sin error, el seed simplemente deja de coincidir. Un lector
nunca hardlinkea, por eso el `subPath` le sirve y le aísla el árbol.

Doctrina y verificación por efecto (mismo `stat -c %d` e inodo idéntico entre los dos lados de
un hardlink): `docs/guides/arr-stack-standards.md` L0 y
`docs/guides/arr-stack-storage-strategy.md` §Partitioning. Triage Q2e de
`.agents/skills/workload-decision-review/SKILL.md` es la misma regla vista desde el veredicto.

## Los dos stores de skills

El repo tiene dos directorios de skills: `.agents/skills/` (67 `SKILL.md`) y `.opencode/skills/`
(11 `SKILL.md`). No son dos mitades de lo mismo.

**Veredicto: los dos stores se cargan.** El inventario de skills de esta misma sesión lista las
siete skills que existen solo bajo `.opencode/skills/` —`adr-author`, `internal-app-exposure`,
`namespace-contract`, `net-probe`, `repository-lookup`, `values-review`, `victoriametrics-ops`—
con esas rutas exactas. Es observación directa, no inferencia: si una skill aparece en el
inventario, se carga. Evidencia de contraste:

1. `docs/adr/113-chart-vehicle-default.md` llama a la tabla de dos carriles de `.opencode/skills/`
   "which the harness never loads". Esa frase describe otro runtime y hoy la observación la
   contradice. No se repite acá: la afirmación correcta es la medible.
2. `.opencode/skills/` no se toca desde 2026-10-23 mientras `.agents/skills/` se toca a diario, y
   las cuatro skills duplicadas (`app-template-workload`, `design-cilium-policy`,
   `helmrelease-baseline`, `workload-decision-review`) son más cortas y más viejas en
   `.opencode/`. El fork ya ocurrió y las viejas no se actualizaron: **en un duplicado, la copia
   de `.opencode/` es la que miente.**

Consecuencia para quien autora: **toda skill nueva aterriza en `.agents/skills/<nombre>/SKILL.md`**,
con `assets/` propio para sus snippets (`docs/conventions/skill-snippet-assets.md`; el
`.opencode/skills/_shared/snippets.md` viejo está deprecado). Pero una regla que vive **solo** bajo
`.opencode/` está viva y no se descarta: siete skills viven ahí y ninguna tiene gemela en
`.agents/`. Cuando el tema tiene guía en `docs/`, la guía gana y la skill es el HOW.

Por qué las filas de arriba siguen nombrando `namespace-contract` y `victoriametrics-ops`: son
las dueñas reales del HOW de su tema y se cargan. Cuando existen dos copias, la fila apunta a
`.agents/skills/`.

## Preguntas abiertas

- **¿Se consolidan las siete skills de `.opencode/skills/`?** Siete viven solo ahí y se cargan,
  así que no son peso muerto; pero `docs/adr/113-chart-vehicle-default.md` todavía afirma que el
  harness no las lee, y esa frase ya no describe la realidad. Lo pendiente es reconciliar el ADR
  con la observación y retirar las cuatro duplicadas viejas. No se ejecutó y esta skill no lo
  asume.
- **¿Quién es el dueño del rung de literatura?** Nadie todavía. `pilot/chaptarr` agrega el rung
  a `docs/guides/arr-stack-standards.md` y activa `media/books` en la topología; hasta que eso
  aterrice, esta tabla tiene una fila vacía a propósito.

## Referencias

- Escalera y rungs: `docs/guides/arr-stack-standards.md`
- Layout y mount contract: `docs/guides/arr-stack-topology.md`
- Storage: `docs/guides/arr-stack-storage-strategy.md`, `docs/adr/114-arr-stack-media-storage.md`
- Propósito: `docs/guides/arr-stack-intent.md`
- Admisión de trackers: `docs/guides/torrent-provider-criteria.md`
- Vehículo de chart: `docs/adr/113-chart-vehicle-default.md`
- PSS de la namespace: `docs/adr/117-media-capability-class-pss.md`
- Hueco de literatura: `odd/tasks/literature-realm.md`
- Snippets por skill: `docs/conventions/skill-snippet-assets.md`
