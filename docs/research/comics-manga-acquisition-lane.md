# Research: carril de adquisición cómics/manga (planeamiento, sin ejecución)

Fecha: 2026-11-20. Estado: PLANNING — inventario de gaps, veredictos y compuertas humanas.
Origen: `odd/tasks/comics-manga-acquisition.md` (T1–T4, S1–S4). Alcance de este
slice: **docs-only**. No habilita proveedor, no compra VPN, no despliega app, no
toca el cluster y no tilda una fila de provider por el operador.

## 1. Pedido del operador y ambigüedad

Ejemplos verbatim (`odd/tasks/comics-manga-acquisition.md:9,25`): `Watchmen`,
`la broma inmortal Shoker`, `20th Century Boys`. La frase completa es
`quiero torrentear Watchmen y la broma inmortal Shoker. Y 20th Century Boys, manga.`

- `Watchmen` y `la broma inmortal Shoker` caen en cómics occidentales ⇒ raíz
  `media/comics`.
- `20th Century Boys` es manga por declaración del operador ⇒ raíz `media/manga`.
- **`la broma inmortal Shoker` es ambiguo**: requiere confirmación humana de la
  obra y la edición exactas (G0). El agente no corrige el título, no infiere una
  edición, no elige un release y no propone un tracker para ese título.

La pipeline que falta va desde proveedor/índice (Prowlarr) → descarga
(qBittorrent tras gluetun) → import con hardlink → biblioteca (`comics/`,
`manga/`) → handoff al reader (Komga). Hoy los extremos reader y storage están
decididos; el tramo de adquisición y el de enrichment no (`odd/tasks/manga-comics-reader.md:4`).

## 2. Veredictos de componentes

| Component | State | Evidence | Decision needed |
| --- | --- | --- | --- |
| Prowlarr / indexers | **Decidido como SSOT; sin proveedor de cómics/manga admitido** | Prowlarr es el SSOT de trackers (`docs/guides/arr-stack-standards.md:27-30`); el conjunto escrito son cuatro índices públicos (Nyaa/YTS/LimeTorrents/AnimeTosho) en `apps/media/base/networking/cnp.yaml:88-140` y `apps/media/base/README.md:75-100`, ninguno de cómics occidentales o manga. El firewall G1–G5 y la regla de `coverage-gap` con nombre viven en `docs/guides/torrent-provider-criteria.md:29-43,164-174`. | G1: nombrar el `coverage-gap` concreto por obra/edición, ejecutar G1–G5 contra definiciones de Prowlarr y páginas del tracker, y que el operador **tique** la fila. El agente nunca la tique ni invente dominios. |
| qBittorrent / gluetun | **Arquitectura decidida; apagado por decisión (`replicas: 0`)** | `apps/media/qbittorrent/base/helm-release.yaml:32-41,103-130` (VPN_TYPE wireguard sin proveedor hasta la compra, `replicas: 0`, firewall de bloqueo); invariantes L1 en `docs/guides/arr-stack-standards.md:19-21`. Sin VPN no hay egress, y eso es el kill-switch, no un fallo a reparar. | G2: re-verificar las keys del proveedor, comprar la VPN, entregar credenciales, reservar el puerto estático y autorizar el paso explícito a `replicas: 1` en el mismo diff. |
| Mylar3 fork | **Pendiente: candidato fase 2 para cómics; sin decisión de fork** | `docs/research/manga-comics-lane.md:73` (downloader de comics, v0.8.3 con push 2026-03-25; adquisición = otra ranura y decisión de egress); `docs/guides/arr-stack-topology.md:85` (Mylar fork sólo con demanda comics USA). | P1/G1: decidir si se adopta (y qué fork), sólo después de G0 y G1; hoy no hay fork elegido. |
| Suwayomi | **Pendiente: candidato fase 2 para manga** | `docs/research/manga-comics-lane.md:74` (Suwayomi-Server, activo, mismo motivo que Mylar3); `docs/guides/arr-stack-topology.md:85` (pendiente para manga). | P1/G1: decidir si se adopta para la pata manga, con su propio `coverage-gap`; no se asume que cubre a `20th Century Boys`. |
| komf | **Pendiente: manual-first; write path sin resolver** | `docs/research/manga-comics-lane.md:71,95` (¿escribe por API de Komga o en archivos? Esa respuesta decide mount propio o sólo API); los mounts de Komga son `subPath` + `readOnly: true` sobre `media/comics` y `media/manga` (`docs/guides/arr-stack-topology.md:24,83`). | G3: decidir el mecanismo de escritura y el propietario de `ComicInfo.xml` antes de automation; hoy NO se habilita. |
| comictagger | **Pendiente: fase 2 como Job; requiere RW y writer único** | `docs/research/manga-comics-lane.md:72` (pinnear commit/digest, no el tag 1.5.5; escribe en cbz/cbr ⇒ mount rw apartado); `docs/guides/arr-stack-topology.md:31,96` (un solo writer por subtree; dos writers sobre el mismo zip pisan tags o dejan DB huérfana). | G3: definir si es el writer de metadata o si komf gana esa ranura, y cómo se resuelve el mount RW sin romper el RO del reader. |
| Komga reader | **Mergeado (#587, fix #602); comportamiento live sin verificar en este lane** | `docs/research/postmortem-2026-11-17-komga-pod-stall.md:5,38` (PR #587 mergeado) y `docs/research/INDEX.md:52-57` (fix PR #602); `odd/tasks/komga-pod-stall.md` sigue con el cierre pendiente en PR #759.Este slice no tiene acceso a cluster y no afirma estado live. | Ninguna para el planeamiento: se hereda la decisión de reader; la verificación post-merge pertenece al closeout de #759, no a este lane. |

## 3. Taxonomía (consume la SSOT, no la reescribe)

La SSOT del layout es `docs/guides/arr-stack-topology.md:9-14,83-98` y L0 de
`docs/guides/arr-stack-standards.md:8`. Este doc la usa:

- `media/comics` y `media/manga` son **raíces y librerías separadas**: los
  matchers difieren (ComicVine vs MangaUpdates/AniList) y Komga las quiere como
  dos librerías con filtros propios (`metadataLibraryFilter`). Mezclarlas rompe
  `komf` por biblioteca (`docs/guides/arr-stack-topology.md:94`).
- `anime` sigue **reservado sin montar**: el anime va a `tv/` vía Sonarr/Jellyfin
  hasta haber demanda y librería dedicada (`docs/guides/arr-stack-topology.md:14,94`).
- `books` es la pata de literatura (**eBooks only**, piloto import-only de
  Chaptarr), no un cajón para cómics: usarlo para comics mezcla `ComicInfo.xml`
  con EPUBs y rompe ambos matchers (`docs/guides/arr-stack-topology.md:72-77,94`).

## 4. Compuertas de decisión (dueño humano explícito)

El agente prepara evidencia y tablas; **quien decide es el operador**. Ninguna
compuerta se considera abierta por silencio o por inferencia del agente.

| Gate | Dueño | Decisión humana requerida | Evidencia que prepara el agente (sin ejecutar) |
| --- | --- | --- | --- |
| **G0 — Obras y autorización** | Operador (Aner) | Confirmar la obra y la **edición exactas** de `Watchmen`, de `la broma inmortal Shoker` (ambiguous: título/obra a confirmar) y de `20th Century Boys`, y autorizar explícitamente la adquisición de esas obras. Sin esto no hay G4 con nombre. | Copiar los ejemplos verbatim; separar cómics/manga; dejar el campo de edición vacío hasta la confirmación. |
| **G1 — Provider y `coverage-gap`** | Operador (Aner) | Aceptar el `coverage-gap` concreto por fuente y **tiquear** el proveedor resultante; aceptar la obligación de seeding (G3 del filtro es humana: reglas del propio tracker) y el presupuesto. El agente no tiquea ni negocia memberships. | Aplicar G1–G5 de `docs/guides/torrent-provider-criteria.md:37-41` en orden: binding en definiciones de Prowlarr, frescura, obligación de seeding, nombre del release, dominios enumerables. Dominios **sólo** de `links:`/API host de la definición de Prowlarr (`docs/guides/torrent-provider-criteria.md:164-182`, `apps/media/base/networking/cnp.yaml:88-140`); tabla `provider / class / dominios verbatim / nota` para que elija el humano (`docs/guides/torrent-provider-criteria.md:173`). |
| **G2 — VPN y plano torrent** | Operador (Aner) | Re-verificar keys y precio del proveedor justo antes de comprar, comprar **un mes** (no anual), entregar credenciales y reservar el puerto estático; autorizar el cambio a `replicas: 1`. | Releer `apps/media/qbittorrent/base/helm-release.yaml:32-41,103-130` y `docs/guides/torrent-provider-criteria.md:126-132`; recordar que `VPN_PORT_FORWARDING_LISTENING_PORTS` está prohibido con torrent clients y que las credenciales van por `ExternalSecret`, nunca en valores. |
| **G3 — Dueño de escritura de metadata** | Operador (Aner) | Decir si `ComicInfo.xml` lo escribe komf (por API) o comictagger (Job con RW), y cómo se resuelve el mount RO de Komga sin dos writers sobre el mismo subtree. | Contraste `docs/research/manga-comics-lane.md:71-72,95` con `docs/guides/arr-stack-topology.md:24,31,96`; ninguna opción se activa hasta la decisión. |

## 5. Slices propuestos (PLANEAMIENTO — no son autorización)

Clases de lane según `docs/conventions/implementation-lanes.md:9-20,60-70`: este
doc es `L2-L3 local` (sólo docs). Los slices de abajo son **propuestas** con su
clase probable; cada uno necesita su propio ODD/Autorización antes de existir.

### P1 — Elección de app de adquisición

- Decisión humana: **Mylar3 fork (cómics) vs Suwayomi (manga) vs import manual**
  desde `torrents/complete`. Puede ser una de cada raíz; no se asume un ganador
  único ni se descarta el import manual. Depende de G0 y G1.
- Forma prevista, si se autoriza: workload app-template (`ADR-113`,
  `docs/adr/113-chart-vehicle-default.md:13`; vendor chart si existe, si no
  bjw-s app-template), `base/` de forma y `production/` de valores de instancia
  (`docs/conventions/kustomize-overlays.md:8-33`). Sin HTTPRoute nuevo: acceso
  directo en-cluster a qBit `:8080` (`apps/media/qbittorrent/base/helm-release.yaml:312-321`),
  Prowlarr `:9696` (`apps/media/base/README.md:17-25`) y gost `:8888` como proxy
  de egress (`docs/guides/arr-stack-standards.md:61`). Prowlarr no syncea
  download clients (`docs/guides/arr-stack-standards.md:28-29`): la app de
  adquisición tendría que configurar qBit por su cuenta.
- Egress: el mundo (`toEntities: [world]`) pertenece a qBit para pares/DHT;
  **no** se copia a Prowlarr ni a una app con peers enumerables; cada dominio
  admitido entra como `toFQDNs` desde la definición y con el tick de G1
  (`apps/media/base/networking/cnp.yaml:88-100`, `docs/guides/torrent-provider-criteria.md:174`).
- Storage: el writer monta `/data` **sin `subPath`** para que `link(2)` entre
  `torrents/complete` y `media/<kind>` no devuelva `EXDEV` y preserve hardlinks
  y seeding (`docs/guides/arr-stack-standards.md:7`, `docs/adr/114-arr-stack-media-storage.md:19-22`).
- Lane: `instant` si el diff son sólo manifiestos de app; `disposable-full` si
  toca CNP/red/estructura Flux. En `disposable-full`, la prueba pre-merge corre
  en k3d desechable (`cilium-dbg preflight validate-cnp`; connectivity como
  INFORMATIONAL). La verificación en el cluster vivo es `live` y **post-merge**,
  con escritor único; no se ejecuta en este lane.

### P2 — Metadata y handoff al reader

- Precondición de directorios: `media/comics` y `media/manga` deben existir como
  `568:568` en el claim antes del primer arranque; es paso humano/ops, no un
  reader creando bibliotecas (`docs/research/manga-comics-lane.md:85-93`).
- Alta de bibliotecas en la **UI de Komga** (`comics` → `/data/media/comics`,
  `manga` → `/data/media/manga`): hoy no hay env var que las cree.
- Backup: la label `recurring-job-group.longhorn.io/komga` va sobre el **Volume**
  (Longhorn no copia labels del PVC), y la biblioteca re-adquirible queda en la
  clase `renewable` con snapshot local y **sin offsite S3**
  (`docs/adr/131-longhorn-lifecycle-classes.md:64-70`, `docs/adr/047-rustfs-s3-buckets-naming-convention.md:17`).
- Metadata: sólo después de G3; komf manual-first y comictagger como Job con RW
  y writer único. Plan de testing futuro: el par `testing:workload` /
  `testing:contract` con resultado esperado `FILLED`/`INCOMPLETE` según lo que
  pueda probarse pre-merge; hoy no se ejecuta.
- Lane: `instant` para valores/Job; `disposable-full` si aparece red o política;
  prueba k3d pre-merge, validación `live` post-merge. Nada de esto está
  autorizado por este documento.

## 6. Constraints técnicos (como planeamiento)

- **Namespace y red:** una sola namespace `media` (L0.5) y labels declaradas en
  Kustomization, nunca duplicadas en los recursos (ADR-045); selectores CNP con
  prefijo de namespace obligatorio (`k8s:io.kubernetes.pod.namespace: media`)
  y `app.kubernetes.io/name: <app>` fijado por app-template, restringidos al
  puerto de la app (`apps/media/base/networking/cnp.yaml:19-70`,
  `docs/guides/arr-stack-standards.md:12-14`). DNS se hereda de
  `ccnp-global-dns-egress`; ningún per-workload `:53`.
- **Kill-switch:** firewall de gluetun nunca desactivado; sin VPN no hay egress;
  `FIREWALL_INPUT_PORTS` para sidecars, `FIREWALL_OUTBOUND_SUBNETS` sin solapar
  el túnel, prohibido `VPN_PORT_FORWARDING_LISTENING_PORTS` con torrent clients,
  `strategy: Recreate` y limpieza de la regla `table 51820`
  (`docs/guides/arr-stack-standards.md:19-21`,
  `apps/media/qbittorrent/base/helm-release.yaml:32-41,97-130`).
- **Storage:** un único claim RWO compartido `qbittorrent-data`, un solo writer
  por subtree, consumidores RO por `subPath`, identidad `568:568 + fsGroup + umask 002`
  (`docs/adr/114-arr-stack-media-storage.md:19-22`,
  `docs/guides/arr-stack-standards.md:7-9`,
  `docs/guides/arr-stack-topology.md:22-31`). Nada de PVC por tipo ni por app.
- **Backup:** clase `renewable` / Renew para medios re-adquiribles: snapshot
  local diario, **sin gasto offsite S3**; lo irreemplazable (DB de app, etc.)
  no se inventa para este carril (`docs/adr/131-longhorn-lifecycle-classes.md:64-70`,
  `docs/adr/047-rustfs-s3-buckets-naming-convention.md:17,31-34`).
- **Vehículo y overlays:** vendor chart si existe; si no, bjw-s app-template;
  raw solamente para CronJob/static-route con razón escrita
  (`docs/adr/113-chart-vehicle-default.md:13`). `base/` = forma,
  `production/` = cuatro categorías de instancia; el layer aggregator es el
  único punto de adopción (`docs/conventions/kustomize-overlays.md:8-33,48-52`).
- **Sin estándares duplicados:** este doc consume `arr-stack-topology.md` y
  `arr-stack-standards.md` como SSOT; no redefine taxonomía, invariantes L0,
  criterio de providers ni reglas de red.

## 7. Non-goals / límite del lane

- Sin claims live, sin `kubectl`, sin cluster, sin red, sin secretos y sin
  afirmaciones de estado live del reader.
- Sin nombres de proveedores nuevos: sólo los ya documentados en el repo; sin
  dominios inventados y sin filas tiqueadas por el agente.
- Sin implementación, manifiestos, Flux objects ni cambios de VPN.
- No se editan los archivos dueños del cierre de PR #759:
  `odd/tasks/manga-comics-reader.md`, `odd/tasks/komga-pod-stall.md`,
  `odd/manga-comics-reader/testing-plan.md` y
  `docs/research/postmortem-2026-11-17-komga-pod-stall.md`. No se agregan links
  `Supersedes` sobre un doc activo.
- El feature document y su cierre pertenecen al parent: este lane sólo produce
  este artefacto y su fila en `docs/research/INDEX.md`.

## 8. Fuentes

- `odd/tasks/comics-manga-acquisition.md` (L1 verbatim, L2 evidencia de scouts,
  base `forgejo/main@68e72fb5c`).
- `docs/guides/arr-stack-topology.md` (SSOT de layout y mount contract).
- `docs/guides/arr-stack-standards.md` (L0 invariantes, L1 plano torrent, L2 índices).
- `docs/guides/torrent-provider-criteria.md` (G1–G5 y disciplina de tick humano).
- `docs/research/manga-comics-lane.md` (veredictos de toolkit y fase 2).
- `apps/media/qbittorrent/base/helm-release.yaml` y
  `apps/media/base/networking/cnp.yaml` (estado decidido del plano torrent y del
  conjunto enumerado de índices).
