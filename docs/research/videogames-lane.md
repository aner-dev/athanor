# Videojuegos — research de la pata: engines, adquisición y reproducción

Status: Research (`feat/arr-stack-videogames`, base `forgejo/main@a8e9e9517`). Specs: `odd/tasks/arr-stack-videogames.md` S5 (engines, input), S6 (tracker).
Cierra S5 y S6. **No** decide topología (S9 → `arr-stack-topology.md`), ni presupuesto de disco (S4 → `videogames-storage-budget.md`), ni viabilidad de hardware (S7/S8 → `games-hardware-viability.md`). Sin MATERIAL secreto.

## 1. Cinco capas que el pedido conflaciona

El pedido original dice "deberíamos usar un emulador específico". La pregunta tiene cinco respuestas distintas, y confundirlas es cómo se termina con metadata en tres lugares y ninguna autoridad:

| Capa | Qué es | Candidatos |
|---|---|---|
| **1. Core** | el motor de emulación | Dolphin, PCSX2, RPCS3, shadPS4, MesenCE, ares, melonDS, Azahar, mGBA, DuckStation, PPSSPP, xemu, Flycast, MAME, DOSBox Staging, ScummVM, Cemu |
| **2. Frontend** | lanzador, input, overlay | RetroArch, ES-DE, Pegasus, o el core suelto con su ventana |
| **3. Library manager** | catálogo + metadata | RomM, ES-DE con su scraper, Skyscraper |
| **4. Adquisición** | de dónde salen los bytes | tracker/indexer, o conjuntos verificados por DAT |
| **5. Save/sync** | partidas y save-states | RomM (WebDAV), Syncthing, memory card por engine |

**Core y frontend no son lo mismo, y "RetroArch" no es un emulador.** RetroArch es un frontend que hospeda cores; cuando se dice "usá RetroArch" se está eligiendo capa 2 y se deja capa 1 sin decidir.

**Restricción legal que ordena el frontend:** DuckStation se relicenció CC-BY-NC-ND y **prohíbe el empaquetado**, así que no puede existir como core de RetroArch (el fork SwanStation existe y va atrasado). Cualquier plan que asuma "todo por RetroArch" ya perdió a el mejor emulador de PS1.

## 2. Catálogo por plataforma

Estado del arte 2026, con la corrección donde la respuesta popular está vieja. El veredicto de host está en `games-hardware-viability.md`; acá sólo se nombra el motor.

| Plataforma | Motor de referencia | Nota / respuesta vieja |
|---|---|---|
| NES | **MesenCE** (fork mantenido; el repo `Senses/…` viejo está abandonado), ares | Mesen migró de repo — la respuesta desactualizada sigue circulando |
| SNES | ares / bsnes, MesenCE, Snes9x (velocidad) | — |
| N64 | **gopher64** (Vulkan), ares (exactitud), Mupen64Plus-Next | "Project64" ya no es la respuesta |
| GameCube / Wii | **Dolphin** | — |
| Wii U | **Cemu 2.x** — open source y Linux nativo desde 2024 | "Cemu es cerrado y sólo Windows" tiene tres años de viejo |
| Switch | **sin respuesta estable**: Ryujinx muerto (2024-10), Ryubing en modo mantenimiento desde 2026-02, forks bajo oleadas de DMCA | "usá Yuzu o Ryujinx": ambos desaparecieron |
| GB/GBC | SameBoy, Gambatte | — |
| GBA | **mGBA** | — |
| NDS | **melonDS 1.1** (modo DSi), DeSmuME (último estable 2022) | "DeSmuME es el emulador de DS" ya no |
| 3DS | **Azahar** (Citra y Lime3DS muertos; Lime3DS archivado 2025-04) | "Citra" |
| PS1 | **DuckStation** standalone (licencia prohíbe empaquetado), Beetle PSX HW | "DuckStation core en RetroArch" — relicenciado, imposible |
| PS2 | **PCSX2 2.8** | — |
| PSP | **PPSSPP** | — |
| PS3 | **RPCS3** | Requisito recomendado 2026: 6C/12T Zen3+ **y** GPU RX 5600XT/RTX 2060 |
| PS4 | **shadPS4** | Experimental, no un plan de biblioteca — ver §4 |
| Xbox (2001) | **xemu** | Activo |
| Xbox 360 | Xenia Canary | Vulkan experimental y soporte Linux completo es un issue abierto (#519) |
| Saturn | Mednafen/Beetle Saturn, Ymir | Ymir es Windows-first en backend gráfico |
| Dreamcast | **Flycast** (+ NAOMI/Atomiswave) | — |
| Arcade | **MAME** | — |
| DOS | **DOSBox Staging** | "DOSBox vanilla/SVN" |
| Aventuras point-and-click | **ScummVM** | — |

## 3. Veredicto del toolkit

**Adoptar: RomM como service del cluster (capas 3+5) · ES-DE o los cores sueltos en la workstation (capa 2) · los engines de §2 (capa 1) · el anexo del vault PKM como plano de conocimiento.**

Por qué, en dos argumentos y no en uno:

**(a) Mantenibilidad.** RomM es el único candidato que es un servicio web con DB, un volumen `/roms` y OIDC — es decir, expresable como `app-template` + CNPG + `ExternalSecret`, que es exactamente la forma de este repo. Batocera, Lakka y ES-DE son aplicaciones de sesión que asumen dueñidad de la máquina; no son recursos reconciliables. Eso las descalifica como pata del arr-stack, no como software.

**(b) Dueñidad de la metadata.** El repo ya decidió que el conocimiento vive **fuera** de la biblioteca (`apps/media/radarr/base/README.md:87-91`). El análogo para juegos es exacto: **RomM es dueño de P0+P1** (identidad y bibliografía: título, año, editor, carátula) como caché renovable — su DB es descartable porque se re-deriva de IGDB o ScreenScraper, y además exporta `gamelist.xml` desde 5.4.0 (`scan.gamelist.export: true`). **El vault es dueño de P3+P4** (crítica y recepción propia). Invertirlo mete un activo irrecuperable adentro de un caché re-scrapeable — el error que el precedente de cine ya nombró.

**Descartados, con razón específica:**

- **Batocera** — es un *appliance OS*: quiere la máquina entera y su propio `/userdata`. No puede ser un servicio del cluster, no se reconcilia, y su scraper duplica la dueñidad de metadata de RomM. Su propio changelog muestra el acoplamiento: renombra carpetas de ROMs e intercambia forks de ShadPS4 entre versiones.
- **Lakka** — el mismo problema de appliance, más angosto. Sigue vivo (6.1 en 2026-02), pero vivo ≠ servicio.
- **RetroArch como biblioteca, o ES-DE+Skyscraper solo** — no hay servidor ni modelo de usuario, y la metadata queda congelada en `.lpl`/`gamelist.xml` que un re-scan pisa en silencio. Además RetroArch no puede hospedar DuckStation por licencia, así que no puede ser el frontend universal.

**Corolario honesto:** la capa 4 (adquisición) es el hueco real. No existe un equivalente de `*arr` para ROMs (§5).

## 4. Los casos duros, dichos sin diplomacia

- **PS3 (RPCS3): no en este host.** El CPU del host *sí* cumple el tier recomendado (6C/12T Zen 3, AVX2 presente; RPCS3 no pide AVX-512). El bloqueo es la GPU: el tier recomendado arranca en RX 5600 XT / RTX 2060, y una Vega de 7 CU con memoria compartida está varios escalones abajo. Menús y títulos 2D, sí; el catálogo pesado, no.
- **PS4 (shadPS4): experimental y por título, no una biblioteca.** Progreso comunitario ~415 "playable" sobre ~2.340 reportes (~18 %), ocho releases estables en 2026. El mínimo formal (2 GB VRAM, Vulkan 1.3, x86-64-v3) es engañoso: el mínimo real por título es otra cosa, y el caso que la prensa especializada mostró a 4K60 (Bloodborne) corrió sobre una RTX 4080. Necesita dumps propios de consola con jailbreak, módulos de firmware, fuentes y clave de trofeos — es decir, **es un proyecto, no una pata de biblioteca**.
- **Xbox 360 (Xenia): no, y doblemente no en Linux.** Vulkan experimental, D3D12 necesita Windows o vkd3d, y "soporte Linux completo" sigue siendo un issue abierto.
- **La corrección que importa:** el pedido nombra cuatro títulos de PS4. **De los cuatro, tres tienen versión nativa de PC** (The Witcher 3, God of War 2018, y RDR — RDR1 desde 2024; RDR2 siempre fue PC). Sólo **Bloodborne** es PS4-exclusivo. La pregunta correcta no es "¿es viable el emulador de PS4?" sino "**¿cuál es la puerta más barata por título?**", y así PS4 queda reducido a un caso de estudio, no a una plataforma.

## 5. Adquisición: la compuerta aplicada

La regla del repo es dura y no admite excepción: **la única fuente sancionada de dominios es la `indexer-definition` de Prowlarr**, y toda fuente pasa los cinco gates de `docs/guides/torrent-provider-criteria.md` (binding existe, binding vivo, obligación de seed sostenible, hueco con nombre, dominios enumerables).

### 5.1 Qué existe de verdad como definición

- Las definiciones viven en `github.com/Prowlarr/Indexers`, YAML Cardigann en `definitions/v11/` (v11 activo desde 2025-08-24, 522+ indexers). El campo `type` es `public | semi-private | private`. **No hay índice por tipo ni por contenido**: enumerar "cuáles son de juegos" es un `grep` sobre descripciones, no una consulta.
- Existen definiciones de juegos: `bitgamer.yml` (private, árbol de consolas + PC), `pixelcove.yml` (+ variante 2FA), `ggpt.yml`, `blueroms.yml` (public, ROMs), y varios repacks públicos.
- **No existen** definiciones para GGn/GazelleGames, Pleasuredome ni Underground-Gamer. Bajo G1 eso **cierra la decisión**: no son admisibles por bueno que sea su catálogo.
- **Prowlarr no tiene tipo de aplicación "juegos"**: el PR #2725 (`New: Gamarr application support`) sigue abierto. Aun con un indexer de juegos admitido, **hoy no hay a quién sincronizarlo** — el "Prowlarr es SSOT" de L2 no tiene consumidor aguas abajo para esta pata. El reemplazo como referencia viva de ese consumidor es **ROMarr**, pendiente de evaluación en sandbox (`docs/research/romarr-evaluation.md`); Gamarr quedó como registro histórico (`docs/research/gamarr-evaluation.md`).
- **No hay categoría ROM en Newznab.** Los ids de consola existen (Console `1000`, NDS `1010`, PS3 `1080`, Console/Other `1090`, PS4 `1180`, PC/Games `4050`, PC/ISO `4020`), pero los autores de definiciones mapean sets de ROM a cualquier id: `blueroms.yml` manda SNES y N64 a `Console/NDS` y PS1/PS2 a `Console/PS3`. **Filtrar ROMs por categoría es no fiable por construcción.**

### 5.2 El modelo que sí produce un corpus demostrable

Los conjuntos verificados por **DAT** son un modelo distinto, no un tracker: un DAT es un manifiesto publicado por grupos de preservación (No-Intro para cartucho, Redump para óptico, MAME/FBNeo para arcade) que declara nombre, tamaño y checksum de cada archivo; la verificación matchea por CRC32+tamaño.

Por qué importa para una biblioteca de *aprendizaje*: **un hash es la única afirmación que sobrevive a re-descargas, re-encodeos y diez años de mover discos.** Un set DAT es un conjunto: la presencia y la ausencia son falsables, así que los huecos se miden en vez de sentirse. Un repack de scene no trae manifiesto — el archivo que tenés es el que armó el uploader, que es justo el ruido que un corpus de estudio tiene que excluir. Y la verificación es determinista y repetible, o sea **forma de CronJob, no de humano**.

### 5.3 Veredicto

1. **Fuente primaria: la lane DAT, no un tracker.** Sets No-Intro/Redump verificados con un gestor basado en DAT (igir) y RomM como lector/catálogo. Queda **fuera del alcance** del firewall de trackers —ese firewall está scopeado a fuentes BitTorrent que Prowlarr puede consultar—, lo que también significa que Prowlarr no participa y la pata necesita su propio par herramienta+lector. Es la única opción que produce un corpus que se puede *probar*.
2. **Fallback: un ancla privada general ya admitida que traiga mapeos `Console/*` y `PC/Games`. No sumar un tracker privado dedicado a juegos por default.** G4 no tiene todavía un hueco con nombre, y cada candidato que pasa G1 (bitgamer, pixelcove) es una segunda economía de invites y una nueva superficie de `links:` para dominios ya cubiertos en parte. Si más adelante aparece un hueco que sólo bitgamer cierra, bitgamer es el candidato admisible (dominio único, definición nativa, árbol de juegos dedicado). Rechazar `blueroms` y los repacks públicos por G2/G4 y por integridad: archivos sin manifiesto.
3. **Título que sólo está en un set DAT y en ningún tracker: no se fuerza por tracker.** Se registra el hueco, se toma de la fuente alineada al DAT, se verifica por hash y se asienta como entrada de corpus. **La ausencia en trackers es en sí el hallazgo que justifica la lane DAT como primaria.**
4. **Costo de mantenimiento:** DAT = **bajo** y con forma de máquina (sin ratio, sin invite, sin seeding; refrescar DATs y re-verificar, ambos cron-ables). Tracker = **alto**: disciplina de ratio/HnR, economía de invites, reglas que no se pueden leer desde afuera (G3 queda sin verificar y lo tiene que aportar el operador), y el riesgo de coherencia de IP que el criterio ya marca — Prowlarr navega desde la IP de casa mientras qBittorrent anuncia por gluetun, que en un tracker privado se lee como account sharing.

## 6. Input y mando

**Cobertura por engine:** RetroArch tiene autoconfig de primera clase para el DS4 (VID `1356`). Dolphin, PCSX2, PPSSPP, DuckStation, RPCS3, Cemu y shadPS4 lo mapean vía SDL2/hidapi; el DS4 es el mando de referencia de PS4 (touchpad y gyro usables como motion). MAME lo toma por SDL. ES-DE lo soporta y arrastra los quirks de RetroArch.

**Quirks que se sienten:** RetroArch tiene dos drivers compitiendo (`udev` vs `hid`); `hid` habilita gyro/acelerómetro pero un dispositivo no puede ser gamepad *y* mouse a la vez, así que touchpad-as-mouse es una limitación conocida. SDL2 oculta touchpad-as-pointer. En todos los engines hace falta remapeo por engine.

**¿Comprar el DS4 original barato?** El DS4 es el mando mejor soportado del ecosistema de emulación y un ZCT2 genuino barato es una compra sana **si podés verificar la unidad**. Advertencias duras:

- **No existe un DualShock 4 USB-C.** v1 = `CUH-ZCT1`, v2 = `CUH-ZCT2` (2016); ambos micro-USB. Un "DS4 USB-C" es clon o es un DualSense. El v2 agrega modo USB de comunicación y lightbar por el touchpad.
- **Las falsificaciones son endémicas.** Referencia de inspección: 210 g el genuino contra 30–40 g menos en los falsos, tornillos PH00 vs PH1, impresión de SHARE/OPTIONS desalineada, strings de sticker equivocados.
- **Latencia Bluetooth:** real pero chica (pocos ms a decenas); USB es el camino seguro de latencia y el v2 soporta modo USB correcto.
- **Baterías de 2013–2019** en el mercado usado.

**Recomendación:** comprar el ZCT2 genuino **sólo si podés pesarlo/inspeccionar el sticker antes**; si no, saltearlo y poner la plata en un 8BitDo Pro 2 nuevo o un DualSense — misma cobertura SDL/XInput, sticks nuevos, sin lotería de falsificación. El "precio barato" del usado es exactamente donde vive el clon.

## 7. Lo que este research no decide

- **Topología y dueñidad de directorios** → S9, `docs/guides/arr-stack-topology.md`.
- **Cuánto entra y qué se descarta por capacidad** → S4, `docs/research/videogames-storage-budget.md`.
- **Qué corre hoy y qué corre con una GPU 16 GB** → S7/S8, `docs/research/games-hardware-viability.md`.
- **El estudio de ROI por obra** → lado vault, según `docs/guides/arr-stack-intent.md` §4.

## 8. Gaps declarados

- G2 (vida del binding) de los candidatos de juegos no se midió por historial de commits; G3 no es verificable desde afuera en ningún tracker privado.
- El conteo de compatibilidad de shadPS4 es seguimiento comunitario, no cifra publicada por el proyecto.
- RomM cambia rápido: la crítica de "metadata atrapada en la DB" quedó obsoleta en 5.4.0 y puede volver a cambiar; re-verificar el doc de exports antes de apostar a la exportación.
