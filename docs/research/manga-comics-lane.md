# Research: carril manga/comics (Komga y el toolkit de lectura)

Fecha: 2026-11-16. Estado: VEREDICTO — Komga titular del carril reader; el resto
del toolkit queda en fase 2 o descartado con razón escrita.
Origen: pedido del operador (ODD manga-comics-reader, S1–S4) + scout
propio sobre GitHub/registry/docs upstream el 2026-11-16 (todo leído en la
fuente, nada de memoria). Alcance del slice: **reader RO solamente** — sin
enrichment (komf/comictagger) y sin adquisición (Mylar3/Suwayomi).

La taxonomía `{movies,tv,music,comics,manga}` es SSOT de S2 y vive en
`docs/guides/arr-stack-topology.md`, commiteado en este mismo slice (commit
`docs(arr-stack): topology SSOT + L0 comics/manga + Komga decidido`); este doc
no la reescribe, la usa.

## 1. Requisitos que deciden

Del pedido (S1) y del homelab (k8s mono-nodo, GitOps):

- Servidor de **comics + manga** sobre una biblioteca local, montada **RO** desde
  el claim del plano torrent (`qbittorrent-data`, `media/comics` + `media/manga`).
  Un lector que escriba ahí rompe el contrato de hardlink de los *arr (D2).
- Cliente de referencia usable en Android/desktop (el consumo real es fuera del
  navegador) + API para automatización futura.
- Imagen oficial, tag estable + digest propio, sin BD externa, chartless
  `app-template` (ADR-113), cero secretos por diseño en v1.
- Nada de rede de metadata ni de bajada: eso es fase 2 y necesita su propio
  veredicto (es una autorización nueva, no un detalle).

## 2. Komga — SÍ (titular)

Evidencia de hoy (2026-11-16, `api.github.com` + registry + docs):

- `gotson/komga`: 6.853 stars, **MIT**, push 2026-11-16 (activo), Kotlin.
  Release `1.30.1` publicada 2026-11-10; imagen `gotson/komga:1.30.1`,
  índice multi-arch (amd64/arm64/armv7), digest re-ído con `crane`.
- Superficie: API REST + OPDS + **Kobo Sync** + **KOReader Sync** (descripción
  upstream). Sirve comics/mangas/BDs/magazines/eBooks — cubre las dos
  bibliotecas del pedido con un solo servidor.
- Operación en este cluster: embebido (sqlite + Lucene en `/config`, sin BD
  externa), corre como uid arbitrario (la imagen no trae `User:` y la doc
  manda pasar `--user`), puerto 25600, `KOMGA_CONFIGDIR=/config`. Encaja con
  el molde navidrome (RO + PVC propio + CNP + HTTPRoute interna).
- Caveat honesto: las **bibliotecas se declaran en la UI**, no hay env var que
  las cree (el placeholder `komga.libraries-scan-startup` sólo inicializa el
  default de la tabla en migración). El manifiesto deja los dos mounts listos;
  el alta de las dos bibliotecas es paso del operador (T0).

## 3. Candidatos y veredictos

| Candidato | Veredicto | Evidencia (2026-11-16) |
|---|---|---|
| **Komga** | **sí, titular** | 6.853★, MIT, release 1.30.1 (2026-11-10), activo; sqlite embebida; API+OPDS+Kobo/KOReader sync |
| **Kavita** | no, salvo pedido explícito | 12.137★, GPL-3.0, v0.9.1.4 (2026-09-02), C#, activo y técnicamente viable. El descarte es decisión del operador (S1), no un déficit técnico: dos servidores de lectura sería dos ranuras |
| **BookLore** | no | 1.355★, AGPL-3.0, v2.4.0 (2026-09-19), Java, activo. Es **otro servidor** con lector propio, Kobo/KOReader sync y OPDS: competiría por la misma ranura que Komga, no la complementa |
| **Komikku** | no | 5.032★, Kotlin, activo (2026-11-16). Lector Android (fork de Tachiyomi), **cliente**, sin servidor: no resuelve el carril |
| **Mango** (`getmango/Mango`) | no | 1.775★ pero **archivado**; último push 2025-03-23. Servidor de manga sin mantenimiento |
| **Readarr** | no | 14.795★, C#, activo. Gestor de libros/audiobooks, **no** es lector y no tiene superficie de comics: no pinta nada en este carril |
| **GonVisor** | no | Búsqueda en GitHub: **no hay upstream canónico verificable**; el único repo que aparece (`mrthomas-darkfire/Gonvisor`, 0★) describe un visor de imágenes CBR/CBZ/PDF **para Windows**. No es servidor, no tiene contenedor ni API: no puede servir a los clientes del homelab. (Lead, no evidencia fuerte: verificado sólo por búsqueda, 2026-11-16) |
| **Mihon** | BYOD, fuera del slice | 25.344★, Kotlin, activo. Lector Android de manga (heredero de Tachiyomi); no hay extensión Komga en el índice `keiyoushi/extensions-source` (recorrido de paths, 2026-11-16). BYOD = el usuario trae sus archivos/fuentes; no se cablea acá |
| **Neko** | BYOD, fuera del slice | 2.825★, Kotlin, activo. Fork de Tachiyomi orientado a MangaDex; mismo veredicto BYOD que Mihon |

Nota de método: los veredictos "no" de esta tabla son **decisiones de alcance**
(una ranura de servidor, un solo lector de referencia), no afirmaciones de que
esos proyectos sean malos. Kavita y BookLore son técnicamente sólidos; si
alguna vez se pide uno, es una decisión nueva con su propio ODD.

## 4. Toolkit de fase 2 (fuera de este slice, con su forma prevista)

| Pieza | Rol | Estado | Forma prevista / condición |
|---|---|---|---|
| **komf** (`Snd-R/komf`) | metadata fetcher para Komga y Kavita | fase 2, **manual-first** | 739★, MIT, release 2.1.0 (2026-09-27), push 2026-09-27. Primero se usa a mano; automatizarlo exige responder **cómo escribe** (API de Komga vs archivos), porque este slice monta la biblioteca **RO**. Ese answer decide si komf necesita un mount propio o sólo la API |
| **comictagger** (`comictagger/comictagger`) | escribe metadata/tags en los cbz/cbr | fase 2, como **Job** | 847★, Apache-2.0. **Ojo pin**: la última release es 1.5.5 (2022-11-26) aunque el repo sigue activo (push 2026-11-16) — un Job de fase 2 debe pinnear commit/digest con razón escrita, no un tag de release. Escribe en los archivos ⇒ necesita un mount **rw** aparte; no puede reusar el RO del reader |
| **Mylar3** (`mylar3/mylar3`) | downloader de comics (fork de Mylar) | fase 2 (adquisición) | 1.472★, GPL-3.0, v0.8.3 (2025-08-17), push 2026-03-25 (8 meses sin commits). El original `evilhero/mylar` está archivado desde 2020. Adquisición = otra ranura y otra decisión de red ( trackers/egress enumerados, molde prowlarr) |
| **Suwayomi-Server** (`Suwayomi/Suwayomi-Server`) | rewrite de Tachiyomi para desktop (manga) | fase 2 (adquisición) | 8.071★, MPL-2.0, push 2026-11-12, activo. Mismo motivo que Mylar3: no entra en un slice de solo-lectura |

Cliente de referencia: **Komelia** (`Snd-R/Komelia`) — 442★, Apache-2.0, release
0.20.0 (2026-09-27), push 2026-11-14, Kotlin/Compose ("Komga media client").
Es el cliente que consume este servidor (Android + desktop); Mihon/Neko quedan
como BYOD del usuario, no como parte del carril.

## 5. Qué queda abierto (nunca silenciado)

- **Alta de bibliotecas**: dos bibliotecas UI (`comics` → `/data/media/comics`,
  `manga` → `/data/media/manga`). Sin eso el servidor arranca vacío.
- **Precondición de directorios**: `media/comics` y `media/manga` deben existir
  en el claim y ser `568:568` antes del primer arranque (el kubelet crea
  `root:root` si falta). Paso humano/ops (T0).
- **Membership de backup**: el label `recurring-job-group.longhorn.io/komga`
  hay que aplicarlo al **Volume** (Longhorn no copia labels de PVC). Hasta
  entonces los RecurringJobs existen y no protegen nada.
- **Heap JVM**: la tier Pequeño deja un heap chico derivado del límite de 512Mi.
  Si el primer scan real da `OutOfMemoryError`, el knob es
  `JAVA_TOOL_OPTIONS=-Xmx<limit>` (consejo del propio upstream) o subir a
  Mediano — con métricas, no adivinando.
- **komf / comictagger**: el bloqueo es el mount RO. Ese es el diseño de fase 2.

## 6. Fuentes

- `api.github.com/repos/{gotson/komga,Kareadita/Kavita,Snd-R/komf,comictagger/comictagger,mylar3/mylar3,Snd-R/Komelia,booklore-app/booklore,komikku-app/komikku,mihonapp/mihon,nekomangaorg/Neko,getmango/Mango,Suwayomi/Suwayomi-Server,Radarr/Radarr}`
  (estrellas, licencia, último push, última release) — leídas 2026-11-16.
- `crane ls gotson/komga` + `crane digest gotson/komga:1.30.1` +
  `crane config --platform linux/amd64` — tag, digest, `User`, `KOMGA_CONFIGDIR`,
  `ExposedPorts`, entrypoint.
- komga.org: `/docs/installation/configuration`, `/docs/installation/docker`,
  `/docs/guides/libraries`, `/docs/faq` — env vars, `--user`, "always use a
  local filesystem for /config", bibliotecas por UI, sin superposición de rutas.
- [application.yml upstream](https://raw.githubusercontent.com/gotson/komga/master/komga/src/main/resources/application.yml)
  (rama master) — `database.sqlite`/`sessions.sqlite`/`tasks.sqlite`/lucene/logs bajo
  `${komga.config-dir}`, `management.*` con `health: roles: ADMIN`,
  `komga.libraries-scan-startup` default false.
- `keiyoushi/extensions-source` (árbol `main`, 2026-11-16) — sin path que matchee
  `komga`: evidencia del "no hay extensión Komga" para Mihon/Neko.