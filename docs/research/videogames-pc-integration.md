# PC games — integración al ecosistema (metadata, PKM, adquisición, storage)

Status: Research (`feat/arr-stack-videogames`). Spec: S5 (eje de reproducción PC), S3 (metadata agnóstica), S10 (docs + estándar).
Hermana de `linux-gaming-wine.md` (ejecución), `videogames-controllers.md` (input), `videogames-ecosystem-reference.md` (dónde investigar) y `videogames-sources-index.md` (compuerta R7). Sin MATERIAL secreto. Sin montos.

Decisión de alcance (2026-11-18, operador): **full integrado** — metadata, PKM/learning y tracking viven en el cluster; la ejecución de binarios vive en la workstation. Los binarios de PC **nunca** entran a `media/games`.

## 1. Los cinco planos

| Plano | Dónde | Dueño | Reconciliable |
|---|---|---|---|
| **L1 Ejecución** | Workstation | Humano | No — config de escritorio |
| **L2 Metadata (P0/P1)** | Cluster | Pipeline de enrichment | Sí — caché re-derivable |
| **L3 Conocimiento (P3/P4)** | PKM (vault) | Humano + agente lector | No — activo |
| **L4 Tracking** | Cluster | Pata juegos | Sí — pero estado propio = irreemplazable |
| **L5 Adquisición** | Mixto | Ver §4 | Solo corpus abierto |

**L1 — Ejecución (workstation).** Steam nativo + Proton 11.x (GE-Proton vía umu como fallback), Heroic/Lutris para GOG-Epic-itch, DOSBox Staging para DOS, Bottles para Win32 suelto. Detalle en `linux-gaming-wine.md` §1. No genera manifiestos en el repo.

**L2 — Metadata.** El plano de enrichment es agnóstico de dominio (`metadata-enrichment.md`): IGDB acuña el id, los DAT prueban integridad, MobyGames trae créditos, y las fuentes P2/P3 son recepción y crítica. Para PC se suman tres fuentes (§2) y **falta** la pieza de integridad: no hay DAT de PC, así que un juego de PC se identifica pero no se verifica.

**L3 — Conocimiento.** El puente PANSOFÍA↔biblioteca ya existe y no distingue fuente: un juego es obra, se estudia con crítica, contexto de autor y empresa. Los juegos de PC entran al vault igual que los de consola. La crítica de videojuegos es P3 y se lee a mano (no hay API de crítica, `videogames-sources-index.md` §2.3).

**L4 — Tracking.** Qué tenés, qué jugás, qué querés jugar, con estado propio (backlog, horas, notas). Es el análogo de RomM sin bytes: **no es re-derivable**, así que cae en la clase `irreplaceable` (ADR-128/ADR-047 refinada) y se respalda como tal.

**L5 — Adquisición.** Ver §4.

## 2. Fuentes L2 para PC

| Fuente | Plano | Modo | Estado R7 | Nota |
|---|---|---|---|---|
| **IGDB** | P0 (+P1) | API REST, 4 rps | **admitida** | acuña el id del dominio; sin entidad de persona |
| **Steam (páginas públicas)** | P0/P1 | JSON no documentado (`api/appdetails`, `api/storesearch`) sin key | **rechazada (b, d)** | (b) sin endpoint ni límite documentado por Valve; (d) duplica P1 de IGDB — solo aporta precio/disponibilidad, que el intent no pide |
| **Steam Web API** | P1 (biblioteca) | API documentada, key gratis, **100.000 llamadas/día** | **rechazada (d)** | (a)(b)(c) cumplen; (d) no: da posesión/tiempo/logros = dato personal P4, no identidad+bibliografía. Reabre solo si el intent acuña un campo de posesión |
| **PCGamingWiki** | P1 (compat/fixes) | MediaWiki+Cargo documentada, **60 req/min**, UA con contacto, `cargoquery` exige bot password desde 2026-08 | **admitida** | cierra "el juego como sistema": requisitos, motor, DRM, rutas de config/save; cruza por `Game.Steam_AppID` |
| **ProtonDB** | P1 (compat Linux) | export mensual **ODbL** (`bdefore/protondb-data`, schema documentado); `/api/v1/reports/summaries` no oficial | **indeterminada** | (a)(b)(c) cumplen; (d) depende de si "corre en Linux" es hueco del intent o categoría — decisión pendiente |
| **MobyGames** | P1 créditos | API de pago por tiers | **admitida (pago)** | único con créditos individuales por rol |
| **OpenCritic** | P2 | API de partners | **admitida** | agregado con instrumento declarado |
| **PCGamingWiki requisitos** | P1 | idem | — | alimenta el veredicto de viabilidad por título |

Verificación R7 hecha 2026-11-18 (scout `mwm7q9xu`). Resultado: **una admitida (PCGamingWiki), dos rechazadas (Steam store b/d, Steam Web API d) y una indeterminada (ProtonDB, esperando decisión de intent)**. Las rechazadas no se usan; ProtonDB no se usa hasta resolver su letra (d). Puente compartido: el **Steam appid** es la llave común de las cuatro, y ninguna matchea id de IGDB directo ni manifiesto DAT (la forma fuerte que pide R7).

**Corrección al pool de fuentes:** `videogames-ecosystem-reference.md` §2 lista sitios de *investigación* (retrorgb, gamepadla, devblogs); este §2 lista fuentes de *datos por título*. Son registros distintos y no se mezclan.

## 3. Lo que este plano NO puede hacer

- **No verifica integridad de un juego de PC.** No hay manifiesto falsable; es el único plano donde la lane DAT no aplica. Un juego de PC se identifica por id de IGDB, nunca por hash.
- **No descarga binarios al cluster.** Sin verificación, el corpus deja de ser auditable y la propiedad "presencia y ausencia son falsables" (`videogames-lane.md` §5.2) se pierde para todo el volumen, no solo para PC.
- **No reemplaza la compra.** La adquisición comercial es del humano, en su workstation, con su cuenta.

## 4. L5 — Adquisición: qué entra y qué no

**Entra (corpus abierto y falsable):**
- itch.io gratuito y demos (licencia declarada por el autor).
- Motores abiertos con datos propios: OpenMW (Morrowind con datos del usuario), OpenRA, Dhewm3.
- Instaladores/offline installers **ya comprados** por el humano, ingresados a mano si se quiere un archivo local.
- Roms de consola: siguen por la lane DAT existente, sin cambios.

**No entra, y por qué (lane rechazada, registrada):**

La vía tracker/torrent para juegos comerciales de PC falla los cinco gates de `torrent-provider-criteria.md` **y** falla R7:

| Gate | Veredicto | Evidencia |
|---|---|---|
| G1 binding existe | **falla** | Prowlarr no tiene tipo de aplicación "juegos" (PR #2725 abierto): no hay consumidor aguas abajo, el "Prowlarr es SSOT" no aplica |
| G2 binding vivo | no evaluable | sin definición no hay historia de commits que medir |
| G3 seed sostenible | **falla** | obligación de seed contra port-forward dinámico; el criterio ya marca el riesgo de ratio |
| G4 hueco con nombre | **falla** | no existe tracker de PC que cierre un hueco que DAT no cierre; para PC no hay DAT en absoluto |
| G5 dominios enumerables | n/a | depende de G1 |
| R7 (a) une a P0 | **falla** | sin manifiesto no hay clave de registro ni match con IGDB |

Riesgos adicionales que el criterio ya nombra: incoherencia de IP (Prowlarr navega desde casa mientras qBittorrent anuncia por gluetun se lee como account sharing) y mantenimiento perpetuo por título (DRM/cracks rompen con cada parche).

`reconsider_if:` aparece un manifiesto falsable (hash publicado y verificable) para juegos comerciales de PC **y** Prowlarr gana tipo de aplicación juegos. Sin esas dos condiciones juntas, la lane no reabre.

### Fuentes de bytes evaluadas (2026-11-18)

| Fuente | Qué es | Veredicto |
|---|---|---|
| **Myrient** | DDL de sets curados, 390 TB | **† cerrada 31-03-2026** (costos). Sucesor: **Minerva Archive**, redistribuido por torrents tras respaldo comunitario de 385 TB |
| **Minerva Archive** | Sucesora de Myrient; magnets por consola | **candidata**: los sets siguen siendo las colecciones que el DAT describe → verificable contra DAT. El magnet por consola es el diseño de distribución de 385 TB, no desprolijidad |
| **hShop** | eShop de 3DS, vivo | fuera de alcance (un solo dominio, 3DS) |
| **pspkg.com** | Paquetes PS3/PS4/PS5, bien mantenido | **rechazada (c, d)**: su catálogo es justo el segmento que este host no ejecuta (RPCS3 no alcanza, shadPS4 ~18-28 % y AAA no bootean, PS5 sin emulador usable). Sin manifiesto verificable. `reconsider_if:` GPU que habilite RPCS3/shadPS4 |
| **apunkagames / superpsx** | Repacks de PC y colecciones PSX | **rechazada (a, b, c, d)**: repack sin manifiesto, sin puente de identidad, sin modo documentado |

Regla que ordena esta tabla: **transporte ≠ integridad ≠ privacidad.** HTTP no descalifica (Myrient y Vimm son HTTP; Minerva es torrent); lo que descalifica es no tener manifiesto verificable o derrotar un control de acceso. La integridad se consigue de dos formas: **retroactiva** (verificar contra DAT) o **propia** (hashear al ingresar y registrar `URL + fecha + sha256`, el patrón `manifest.jsonl` de R5).

**Interfaz que sí queda abierta:** el writer de `media/games` recibe archivos verificados y es source-agnostic. Cualquier fuente futura que produzca archivos con hash entra por ahí sin rediseñar storage, CNP ni reader.

### Extensión 2026-11-19 — URLs pasadas por el operador

Research directo sobre las URLs del pedido. La regla de arriba se aplica sin excepciones: primero integridad, después licitud y modo de acceso; el transporte (HTTP o torrent) no decide nada por sí solo.

| Fuente | Qué es | Veredicto |
|---|---|---|
| **Vimm's Vault — PS3** | HTTP en `.7z`; 4514/4523 media (99,8 %), sync diario con Redump, DAT 2026-11-17, 4460 disc keys y carátulas de GameTDB | **rechazada**: integridad sí (hash contra DAT), licitud no — distribución sin licencia, con purga de 2024 por pedido de titulares; además sin modo de acceso automatizado declarado. `reconsider_if:` fuente autorizada y modo documentado |
| **CoolROM** | Catálogo PSX con páginas por juego; sin manifiesto ni hash publicado; señales de confianza mixtas (redirects, reseñas bajas) en el research de 2026-11-19 | **rechazada (integridad)**: no hay nada que verificar contra DAT. La impresión de que «parece muy buena» no sobrevive al contacto con la página: es texto editorial, no una fuente automatizable |
| **Romspedia / Romsdl / Romsmania** | Agregadores SEO genéricos de ROMs de PS3, con texto de relleno y sin modo de acceso declarado | **rechazada (integridad, acceso)**: sin hash, sin cobertura verificable, sin límite documentado |
| **`duckstationbios.com` / `archive.org/details/Duckstation-PS1`** | El primero es documentación que declara no hostear BIOS; el segundo incluye `SCPH7501.BIN` y un APK de 2022 | **rechazada (licitud)**: BIOS con copyright de Sony y sin dump propio; `checked for malware` del curator no es licencia. El hueco de BIOS ya tiene dueño en ADR-129 §4 |
| **GBAtemp «My PS1 Packs»** | HD texture packs alojados en una carpeta de 4shared | **rechazada (acceso, integridad)**: host con enlaces no durables, sin hash; consumo humano, nunca pipeline |
| **`digitalfoundry.net/games/browse?system=ps3`** | Base de datos de juegos con scores y fechas (`Data by Family Gaming Database`) | **rechazada como fuente de bytes**: sirve a lo sumo para armar una wantlist, no para el writer; su veredicto R7 está en `videogames-sources-index.md` §1 |

**Frontera de agente:** ninguna de estas filas autoriza descarga, creación de cuentas ni activación de fuentes. La elección de fuentes y trackers sigue siendo decisión del operador; el writer source-agnostic queda listo para recibir archivos con hash cuando esa decisión exista.

## 5. L4 — Tracking: diseño propuesto

Separar dos preguntas, porque son dos dueños distintos y el repo ya modela cinco capas:

| Pregunta | Dueño | Por qué |
|---|---|---|
| **¿Qué tenés?** | **RomM** (ya decidido, ADR-128) | consumer RO de `media/games`, dueño de P0/P1; su modelo es ROM+emulador |
| **¿Qué jugás / qué querés jugar?** | **Ryot** (propuesta) | único tracker self-hosted con estado + backlog + rating sobre IGDB |

**Ryot** — tracker personal de consumo (cine/TV/libros/juegos). Postgres obligatorio, GraphQL, OIDC nativo (`SERVER_OIDC_CLIENT_ID`/`ISSUER_URL`, `USERS_DISABLE_LOCAL_AUTH`), juegos vía IGDB/Twitch. Deployable como app-template + CNPG; sería el primer workload del repo que bindea **OIDC** en vez de forward-auth.

Costo honesto: Ryot es tracker de *vida*, no solo juegos, y exige Postgres + credenciales Twitch. Si el alcance se limita a juegos, la alternativa coherente con el repo es **no meter app**: P3/P4 viven en el vault y `apps/media/radarr/base/README.md:87-91` prohíbe enriquecer dentro de la biblioteca.

Descartados con razón: **Gameyfin** (catálogo/scanner + descarga por web; no tiene estado de juego por usuario — no es tracker); **Playnite** (desktop Windows, no reconciliable); **GameVault** (lead sin verificar). RomM sí tiene tracking propio desde v3.6/5.x (`romm_activity`, `romm_play_sessions`, now-playing auto-mark) pero su modelo sigue siendo ROM+emulador: vale para consola, no para PC.

`reconsider_if:` si RomM generaliza su tracking a títulos no-ROM, Ryot deja de hacer falta y se evita un workload nuevo.

## 6. Storage dimensionado por el intent real (corrección)

Este plano corrige la subestimación de la primera versión: dimensionar por corpus chico era incorrecto si el intent real incluye juegos de PC comerciales.

- Juego de PC moderno: **10–100 GB** por título; algunos AAA >150 GB.
- 10 títulos = 300 GB–1 TB; 50 títulos = 1,5–5 TB.
- Consolas hasta PS2: decenas de GB en total (ROMs); GameCube/Wii/PS2 suman más; PS3 en adelante es marginal en este host (`games-hardware-viability.md`).
- **El número actual (271 GB libres) no sostiene este plano.** El horizonte NAS 16 TB deja de ser "futuro" y pasa a ser **prerrequisito** de L5 si el intent es una biblioteca de PC.
- Consecuencia heredada: `games/` cuelga de `media` con volumen único (ADR-114 prohíbe partir el filesystem) y clase `longhorn-media-retain` replica 1. Un corpus de PC en TB no cabe en el volumen actual: la decisión de NAS precede a cualquier adquisición de PC, no al revés.

## 7. Seed de RSS (diferido a su propio worktree)

El RSS **no** va en esta lane: sin dependencia técnica con L1-L5, y es un workload stateful nuevo (DB + CNP egress + OIDC) que conviene nacer después y copiando decisiones ya probadas.

Cuando se abra, el OPML inicial sale de `videogames-ecosystem-reference.md` §2, podado por uso real:
- RetroRGB weekly roundup, GamingOnLinux, Dolphin/PCSX2/ares progress reports, omni-games DAT diffs, Hidden Palace, VGHF, GTAForums-adjacent no.
- Excluidos por §4 de esa reference (retroreloaded, arcadepunks, videocardz, thegamer, androidauthority).

Orden recomendado: cerrar esta lane → vivir con el seed 2-3 semanas → abrir worktree RSS con el OPML ya podado.

## 8. Pendiente (no medido)

- [x] R7 de las cuatro fuentes (2026-11-18): PCGamingWiki admitida; Steam store y Steam Web API rechazadas; ProtonDB indeterminada.
- [ ] Resolver la letra (d) de ProtonDB: ¿"corre en Linux/Protón" es un hueco del intent o una categoría? Sin eso no se admite ni se rechaza.
- [ ] Confirmar requisito real de la key de Steam Web API (si exige cuenta no limitada/con compra) — no verificado en doc primaria. Irrelevante mientras esté rechazada por (d).
- [ ] ToS de Steam: el Subscriber Agreement no se pudo extraer (0 matches sobre "automated/scrap/crawl"). No afirmar ni negar prohibición de fetching.
- [ ] Decidir L4: ¿Ryot (workload + Postgres + OIDC) o no-app (export al vault)? El diseño está en §5; la decisión es del operador.
- [ ] Storage: medir el corpus real una vez elegido el primer lote de títulos; el NAS es prerrequisito declarado, no medido.
- [ ] Re-evaluar la lane rechazada solo si se cumple el `reconsider_if` de §4.
