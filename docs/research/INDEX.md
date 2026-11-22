# Research Index — `athanor` homelab

Snapshot `2026-11-21`. Statuses mirror each file's own header; source of truth
is the file itself, not this table. Rule: one row per doc, newest first within
each section; incident chains stay together in timeline order with the verdict
on one line. Engram mirror topic is noted where one exists (recovery path:
`mem_context` → `mem_search` by topic → `mem_get_observation`).

## Standing references

| Doc | About |
| --- | ----- |
| [cilium-issues-index](cilium-issues-index.md) | Every Cilium issue touched: live FQDN state, open upstream with local verdicts, ruled-out one-liners, decoders |

## Incident chain: Longhorn silent backup gap (2026-10-28 → 2026-11-18)

Read in timeline order. Verdict: per-app labels never enrolled (PVC label does not propagate) + `default` group with no jobs = scheduled silence; fix in 5 layers (ADR-131 lifecycle classes, 4 class jobs, 18 live labels, ordered shutdown, per-volume observability), proven by a disposable chaos loop with zero leftovers. First 03:10 firing post-merge pending.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-18 | [postmortem-2026-11-18-longhorn-plane](postmortem-2026-11-18-longhorn-plane.md) | **Start here**: timeline, ruled-out hypotheses, 5-layer fix, open threads |
| 2026-11-18 | [TIL firing-not-label](../til/2026-11-18-longhorn-firing-not-label.md) | One-idea version: the label does not protect, the firing does; job before label |
| 2026-11-18 | [TIL retain-no-autogc](../til/2026-11-18-longhorn-retain-no-autogc.md) | One-idea version: Retain never GCs; manual teardown order + `--wait=false` |

## Incident chain: gateway Envoy→pod stall (2026-11-02 → 2026-11-04)

Read in timeline order. Verdict: BPF host routing drops the TPROXY reply;
fix H1 `bpf.hostLegacyRouting: true` (PR #290). Engram topic:
`gateway-envoy-2026-11`.

| Date | Doc | One line |
| ---- | --- | -------- |
| 2026-11-02 | [TIL cilium-l7-proxy-outage](../til/2026-11-02-cilium-l7-proxy-outage.md) | Sibling CNP-leg view: L7 proxy stalls, L4 passes; live-patch proof |
| 2026-11-03 | [cilium-envoy-human-guide](cilium-envoy-human-guide.md) | Mechanism deep-dive + recall drills (14 concepts, open threads) |
| 2026-11-04 | [gateway-envoy-postmortem](gateway-envoy-postmortem.md) | **Start here**: timeline, 10-hypothesis ladder, fix, lessons |
| 2026-11-04 | [TIL gateway-envoy-bpf-host-routing](../til/2026-11-04-gateway-envoy-bpf-host-routing.md) | One-idea version: identical xDS diff ⇒ reply-path; knob + precedents |

Live trackers (ephemeral, retire with the worktrees): `odd/tasks/gateway-envoy-repair.md`
(Lane A, L1–L30), `odd/tasks/cilium-update.md` (Lane B 1.20.4, L1–L11).
Upstream: `cilium/cilium#49784` (ours, open), `#35559`/`#30510`/`#32592`
(same-signature precedents).

## Incident chain: pod→proxy L7 hand-off (2026-11-13 → 2026-11-15)

| Doc | About |
| --- | ------ |
| `postmortem-2026-11-16-forgejo-oidc-rollout.md` | Tres caídas completas del forge (#430, #442, 2026-11-15) por poner el fetch OIDC en un init con `strategy: Recreate`; por qué la VIP, el HTTP in-cluster y el ClusterIP solo fallaron cada uno en distinto punto; el endpoint TLS in-cluster con ClusterIP pinneada; los cuatro chequeos previos y la receta de revert
| `postmortem-2026-11-15-datapath-handoff.md` | Dos caídas de DNS cluster-wide y una del ingress causadas por enganchar proxies cuyo hand-off pod→L7 está roto; los tres valores de Cilium que no eran el fix; el lazo DNS→Flux→artefacto viejo; espacio de soluciones S1-S5 |
| `cilium-issues-index.md` | Sección `Pending (NOT FILED)` actualizada: mecanismo medido (`transparent=null` + TPROXY contando), contrapruebas y los cuatro valores retirados |
| `cilium-gateway-l7-upstream-issue.draft.md` | Draft parkeado (Cilium no procesa issues de IA); update 2026-11-15 con el mecanismo y la nota de alcance DNS |

## Incident chain: Komga double volume-entry stall (2026-11-17)

| Doc | About |
| --- | ----- |
| [postmortem-2026-11-17-komga-pod-stall](postmortem-2026-11-17-komga-pod-stall.md) | **Start here**: pod 1h en `ContainerCreating` sin IP; k3s.log nombra `failed to process volumes=[comics]`; throwaways A/B/C prueban shape→fix; rev 2 race + `suspend/resume`. Fix PR #602. Engram topic: `komga-pod-stall-2026-11-17` |
| [TIL komga-double-volume-entry](../til/2026-11-17-komga-double-volume-entry.md) | One-idea version: dos entries del mismo PVC cuelgan el kubelet; una entry + N mounts arranca |

## Other research

| Doc | About |
| --- | ----- |
| [tor-http-connect-sidecar](tor-http-connect-sidecar.md) | 2026-11-22 · Design-only Tor daemon + gost HTTP CONNECT sidecar for a future Miniflux: anonymity from Tor `SocksPort` 9050, remote DNS, fail-closed/E1 leak gates, not a cluster-wide proxy |
| [annas-archive-vpn-decision](annas-archive-vpn-decision.md) | 2026-11-22 · Research-only AA+VPN: ADR-132 sigue Proposed, sin compra ni credenciales; member-key vs torrent list, 28.9 TB de metadata, proveedores PF/audit, gates humanos de pago/legal/exposición y claims stale a no repetir |
| [gost-egress-scope-decision](gost-egress-scope-decision.md) | 2026-11-22 · Decisión de alcance del HTTP proxy: intent original arr/media-only, por qué cluster-wide es pensable pero no autorizado, veredicto media-only, triggers, contrato estable y corrección v2→v3 |
| [proxy-engine-map](proxy-engine-map.md) | 2026-11-22 · SSOT terminológica de proxies: dirección/capa por engine (gost v2, go-gost v3, tinyproxy, privoxy, HAProxy, Envoy, frp, rathole, Tor), consecuencia en CNP, sucesión v2→v3 y backlog derivado |
| [ebook-acquisition-backend-evaluation](ebook-acquisition-backend-evaluation.md) | 2026-11-22 · rsoul / Stacks / Readarr como supuesto motor de eBooks: Stacks es cola de descargas de Anna's Archive, rsoul consume la wanted list de Readarr y delega el import; PDF sin camino validado; veredicto **no integrar** y piloto de Chaptarr como único carril vivo |
| [miniflux-rss-retention](miniflux-rss-retention.md) | 2026-11-22 · Veredicto: con defaults no hay noticias acumuladas durante años (archivado 60/180 d); sin wipe semanal/mensual — destructivo sin Barman/off-site — y medir crecimiento antes de decidir |
| [homelab-functional-necessities-rationale](homelab-functional-necessities-rationale.md) | 2026-11-21 · SSOT del porqué: gaps funcionales/profesionales lifespan oriented; cada respuesta ligada a evidencia, no inventario |
| [rss-reader-selection](rss-reader-selection.md) | 2026-11-21 · RSS/Atom como protocolo pull + veredicto Miniflux vs FreshRSS/CommaFeed: filtrado, privacidad, seguridad y K8s fit |
| [comics-manga-acquisition-lane](comics-manga-acquisition-lane.md) | 2026-11-20 · Planeamiento docs-only de la pipeline de adquisición cómics/manga: ejemplos verbatim del operador con `la broma inmortal Shoker` ambigua (G0), veredictos de Prowlarr/qBit-gluetun/Mylar3/Suwayomi/komf/comictagger/Komga, taxonomía `comics/` vs `manga/` desde la SSOT, compuertas G0–G3 con dueño humano y slices P1–P2 propuestos (sin proveedor, VPN, manifiesto ni cluster) |
| [tankarr-manga-pilot](tankarr-manga-pilot.md) | 2026-11-20 · Piloto semántico de Tankarr `v0.16.0` contra `20th Century Boys`: negative control y fixture de 249 capítulos pasan (2 tests, exit 0); veredicto **semántica PASS / deployment NOT READY** — chart OCI, UID/GID 568, PVCs, auth/secreto y gates provider/VPN siguen bloqueantes |
| [abs-audio-optimization-engine](abs-audio-optimization-engine.md) | 2026-11-20 · Research T1: ¿reinventamos la optimización de audio? El encoder ya existe (`ffmpeg`/`libopus`); `abopus` aporta la política de Opus 24-32k mono y `ffmpeg-skill` la disciplina probe→dry-run→verify, pero ninguno cubre ABX + backup + API de ABS. Veredicto: capa propia delgada, sin dependency nueva; Opus 32k mono candidato con AAC-LC 64k mono como fallback |
| [ci-throughput-decisions](ci-throughput-decisions.md) | 2026-11-19 · Decisión de la ronda: triggers primero (skip-ci/path gate), concurrencia ya cubierta por el default de Forgejo, caché condicional a baseline (servidor interno + PVC → vendor action → gha-cache-server → RustFS/R2), capacity 3 solo con 48 h de métricas |
| [ci-provider-reanalysis](ci-provider-reanalysis.md) | 2026-11-19 · Reanálisis de GitHub Actions / providers externos: costo hosted ≈ USD 0.10/PR no es el bloqueo; lo son checkout vendoreado, secret boundary, registry, gate plumbing y política mirror-only. Forgejo sigue autoritativo; revisar solo con espera de cola medida |
| [emu-config-as-code](../guides/emu-config-as-code.md) | 2026-11-19 · Guía operativa de la config de emulador como código (Slice B, S5-S6): perfil TOML en el repo (`config/arr-stack/emu/duckstation.toml`), applier idempotente con merge quirúrgico sobre `settings.ini`, backup one-time y readback (`scripts/emu-apply.py`, 0/2/3/4), `--check` como gate de drift, y el smoke end-to-end `scripts/emu-smoke.sh` (identidad del firmware OpenBIOS MIT → config aplicada → arranque bajo `xvfb-run` sin `No BIOS image found`, hueco nombrado y exit 4 si algo no pasa). Declara el 404 de la URL canónica del OpenBIOS y por qué el chequeo de arranque es evidencia negativa sin imagen de disco |
| [sdrl-ps1-adapter](../guides/sdrl-ps1-adapter.md) | 2026-11-19 · Guía operativa del primer adapter de bytes-source (`sdrl_ps1_disc`, `ps1-own-media`): `SDRL_PS1_SOURCE_DIRS` + `SDRL_PS1_DAT`, identidad tamaño + CRC32, `.cue`/`.bin` → `.chd` con `.m3u` en orden de discos, `promote` sólo con `VERIFIED`; sin descarga de ROM ni BIOS, y el hardware (lectora Redump + discos propios) como dependencia pendiente |
| [sdrl-n64-adapter](../guides/sdrl-n64-adapter.md) | 2026-11-19 · Guía operativa del segundo adapter de bytes-source (`sdrl_n64_cart`, `n64-own-cart`): `SDRL_N64_SOURCE_DIRS` (orden preservado) + `SDRL_N64_DAT`, tabla de byte-order `.z64`/`.v64`/`.n64` con *magic bytes* y normalización a `.z64` big-endian **antes** de verificar, identidad tamaño + CRC32 contra el set No-Intro BigEndian, `promote` sólo con `VERIFIED`; sin descarga de ROM ni BIOS, y el hardware (dumper + cartuchos propios) como dependencia pendiente |
| [sdrl-ps2-adapter](../guides/sdrl-ps2-adapter.md) | 2026-11-19 · Guía operativa del tercer adapter de bytes-source (`sdrl_ps2_dvd`, `ps2-own-media`): `SDRL_PS2_SOURCE_DIRS` (orden preservado) + `SDRL_PS2_DAT`, **sólo** `.iso` de 2048 bytes por sector (un `.bin` de 2352 se rechaza en vez de re-sectorizarse), identidad tamaño + CRC32 contra el DAT Redump PS2 medida **antes** de `chdman createdvd`, `.m3u` en orden de discos, `promote` sólo con `VERIFIED`; sin descarga de ROM ni BIOS — la BIOS de PS2 queda fuera del corpus y el adapter no la produce — y el hardware (lectora de DVD + discos propios) como dependencia pendiente |
| [sdrl-gc-adapter](../guides/sdrl-gc-adapter.md) | 2026-11-19 · Guía operativa del cuarto adapter de bytes-source (`sdrl_gc_disc`, `GameCubeDiscDriver`, `gc-own-media`): `SDRL_GC_SOURCE_DIRS` (orden preservado) + `SDRL_GC_DAT`, ISO 1:1 de CleanRip con `.bca` opcional **conservado fuera de la identidad**, identidad tamaño + CRC32 contra el DAT Redump GC medida **antes** de `dolphin-tool convert -f rvz -c zstd`, `dolphin-tool verify` para el contenedor, `.m3u` en orden de discos, `promote` sólo con `VERIFIED`; sin descarga de ROM ni BIOS — GameCube no pide archivo de arranque y el adapter no genera ninguna — y el hardware (Wii con HBC + CleanRip, o lectora de la lista Redump, + discos propios) como dependencia pendiente |
| [sdrl-ingest-pipeline](../guides/sdrl-ingest-pipeline.md) | 2026-11-19 · Pipeline de ingest hasta la puerta de la bytes source: topología `incoming/`→`verified/`→`media/games`, escritor único (ADR-129 §2), seeding por hardlink, handoff a Enrichment por `inbox.jsonl`, perfiles de firmware por emulador (OpenBIOS MIT activo; PCSX2/shadPS4 de consola, RPCS3 de vendor). Contrato: [acquisition-sdrl](../conventions/acquisition-sdrl.md) |
| [sdrl-ps3-adapter](../guides/sdrl-ps3-adapter.md) | 2026-11-19 · Guía operativa del quinto adapter de bytes-source (`sdrl_ps3_disc`, `PS3DiscDriver`, `ps3-own-media`): `SDRL_PS3_SOURCE_DIRS` (orden preservado) + `SDRL_PS3_DAT` + `SDRL_PS3_KEY_IDS` (**sólo identificadores de clave, nunca bytes**), **sólo** ISO ya descifrado (firma ISO9660 `CD001` en `0x8000`; un volcado cifrado se rechaza con el motivo de clave separada, y no hay descifrado implementado), identidad tamaño + CRC32 contra el DAT Redump PS3, sin paso de contenedor (el ISO es lo que abre RPCS3), `.m3u` en orden de discos, `promote` sólo con `VERIFIED`; sin descarga de ROM, firmware ni clave —la clave es un artefacto separado del operador y vive fuera del corpus— y el scope es el residual Clase B, porque 57,4 % de los notables de PS3 tienen build de PC y son Clase A/Proton |
| [sdrl-bytes-source-adapters](sdrl-bytes-source-adapters.md) | 2026-11-19 · Plan de adapters de bytes-source posteriores al contrato (PS1, PS2, N64, GameCube, PS3): procedencia registrada (opcional), hardware, formato, DAT y modo de fallo por plataforma. Los adapters son dependencia del contrato, no de toda la infraestructura; los bytes reales esperan hardware/medios propios. Las cinco filas están implementadas; el hardware sigue pendiente |
| [romarr-odd-gaps](romarr-odd-gaps.md) | 2026-11-19 · T6 del ODD ROMarr: registro único de huecos restantes por task (API `/api/v1/...`, MCP, bus factor, DAT/igir, `IMPORT_MODE`, applier live, bytes reales, política sin fuente concreta, selector sin promoción) y qué los cerraría; trackers y plan cerrados, incidentes Forgejo/CI ya reparados y ningún resultado inventado |
| [romarr-evaluation](romarr-evaluation.md) | 2026-11-19 · T1 del ODD ROMarr: evaluación en sandbox ejecutada — arranque offline limpio, semillas sin cambios, library scan de `/roms`, auth (`ROMARR_API_KEY` vs `ROMARR_PASSWORD`) y superficie **sin versión** medida. Correcciones explícitas: Manual Import es UI, no API; `/api/v1/...` del upstream queda sin medir. Conclusión: config-as-code + bridge de directorios, nunca `media/games` |
| [romarr-torrent-sources](romarr-torrent-sources.md) | 2026-11-19 · T0 del ODD ROMarr: taxonomía de Data Sources de Magnet/Torrenting según la doc oficial —search sources (Prowlarr/Torznab/Newznab/RSS), download clients por protocolo, plugins de ROM Hub y library backends—, flujo de alta y paths, modelo de credenciales nombres-only, seccomp obligatorio y por qué un magnet público no auto-admite RE1. Sin tracker recomendado ni fuente habilitada por el agente |
| [gamarr-evaluation](gamarr-evaluation.md) | (histórico) Gamarr en Podman --network none: no toca archivos ajenos, escribe solo su DB; definicion precisa de cableado operativo; candidato rechazado (mono-autor, superficie mas debil), nunca integrado |
| [ps5-emulation-landscape](ps5-emulation-landscape.md) | PS5 emu curado: KytyPS5 vs AnyPS5 (relinker) vs SharpEmu, como leer trackers, rpcs5.com rechazada (checksum vacio) |
| [gpu-post-operations](gpu-post-operations.md) | Runbook diferido: baseline pre-GPU, criterios de aceptacion por plataforma, migracion (carve-out, hardware-limits, contencion) |
| [emulator-bios-and-media-prep](emulator-bios-and-media-prep.md) | BIOS por emulador (quien la pide, como verificar por CLI), CHD/RVZ/CSO con comandos exactos, multi-disco .m3u |
| [emulator-shader-pipeline-cache](emulator-shader-pipeline-cache.md) | Stutter de shaders: PSO inmutable, palancas Mesa/DXVK/emuladores, checklist de 7 pasos, mitos |
| [videogames-pc-integration](videogames-pc-integration.md) | PC games full: 5 planos, fuentes L2 (4 propuestas R7), L5 corpus abierto + lane rechazada, storage corregido por intent |
| [windows-compat-raven-rust](windows-compat-raven-rust.md) | Raven (R, C++, pre-alpha sin release) y Rust sin reemplazo de Wine: veredicto curiosidad |
| [joystick-sensors-hall-tmr](joystick-sensors-hall-tmr.md) | Potenciometro vs Hall vs TMR: fisica, timeline, tabla gamepadla, mitos, recomendacion de compra |
| [linux-gaming-wine](linux-gaming-wine.md) | Wine/Proton y stack Linux para PC games: por caso, limite DAT/RomM, gaps por medir |
| [videogames-ecosystem-reference](videogames-ecosystem-reference.md) | Ecosystem reference: 2 semilla + 12 indie + 7 creadores + 6 rechazo; §5 tabla 3 mandos lista para ficha |
| [videogames-controllers](videogames-controllers.md) | Mandos arr-stack 2026-11-18: A1 Ultimate 2C ROI, A2 Ultimate 2 TMR + DualSense optima, B originales por titulo; extiende lane §6 |
| [youtube-egress-privacy](youtube-egress-privacy.md) | 2026-11-18 · Egress para ytdl-sub: directo residencial por default, proxy gluetun opt-in, Tor descartado; con trigger de revisión |
| [document-management-alternatives](document-management-alternatives.md) | 2026-11-17 · DMS paperless-like para LIFESPAN: paperless-ngx diferida por cociente, carpeta + toolkit-CLI elegida (ADR-128), piloto liviano de fase-2 con gates G0–G4 |
| [factura-e-study-strategy](factura-e-study-strategy.md) | 2026-11-17 · Orden de estudio Factura E (CUIT → PV E → MiPyME → prueba) y filtro de tutorial: ningún video ni link profundo se afirma sin verificar |
| [post-job-operations](post-job-operations.md) | 2026-11-17 · Checklist del día que se firma la oferta: alta de monotributo, punto de venta E y primer vault; roles en git, valores fuera |
| [homelab-dashboard](homelab-dashboard.md) | Homepage Fase 1, arr-dashboard DEFER con trigger; SparkBox descartado (appliance, no chart) |
| [matrix-selfhost-audit](matrix-selfhost-audit.md) | Matrix selfhost pre-deploy audit: k8s vs host, Synapse vs Dendrite vs Conduit-family — verdict Synapse monolith + CNPG, docs-only |
| [honor-x6a-plus-edge](honor-x6a-plus-edge.md) | Honor X6A Plus measured baseline (whitelist-only): WDY-LX3/Android 14/arm64/mt6765, udev+USB outcome, DroidDesk Zink mapping, S10, docs-only |
| [droiddesk-edge](droiddesk-edge.md) | DroidDesk (Linux-on-Android, inverse of Waydroid) encuadrado contra el plan ZeroClaw móvil: S8 edge-executor headless + S9 cero secretos en el teléfono, docs-only |
| [postmortem-2026-11-14-contingent-dns-grant](postmortem-2026-11-14-contingent-dns-grant.md) | DNS granted by identity only worked while the node translated the ClusterIP pre-policy; address lanes shipped (`c5df5f20`), no outage |
| [postmortem-2026-11-18-gh-cli-popups](postmortem-2026-11-18-gh-cli-popups.md) | 2026-11-18 · Cada `gh` pedía Allow con el hijo 6h live: el harness estaba bien, los ejemplos lo esquivaban (`secret-tool` inline = un Allow por comando); fix doctrinal T1–T3 + proof live cero diálogos. Engram topic: `gh-cli-popups-2026-11-18` |
| [postmortem-2026-11-22-gh-popup-recurrence](postmortem-2026-11-22-gh-popup-recurrence.md) | **Doc Steel** · Por qué el pop-up sobrevivió a cuatro fixes: el merge llegó al repo pero no al lector (96/161 worktrees sin S12, 5 skills globales con `gh` bare, sin fallo cerrado); suite de superficie, guard exit 97 y doctor de lanes. Engram topic: `gh-popup/root-cause` |
| [soulseek-ui](soulseek-ui.md) | ¿Nicotine+ es la mejor UI de Soulseek? Verdict: Nicotine+ desktop, slskd server/web |
| [bitmagnet](bitmagnet.md) | Bitmagnet as Prowlarr indexer — verdict DEFER, with trigger |
| [floci-vs-opencloud](floci-vs-opencloud.md) | floci vs OpenCloud for a selfhosted cloud in the homelab |
| [alchemy-topology](alchemy-topology.md) | — |
| [data-eng-narrative](data-eng-narrative.md) | — |
| [linkedin-alternatives-roi-geo](linkedin-alternatives-roi-geo.md) | — |
| [mutt-wizard-analysis](mutt-wizard-analysis.md) | — |
| [observability-demand-audit](observability-demand-audit.md) | — |
| [observability-logs-traces-rationale](observability-logs-traces-rationale.md) | — |
| [pimalaya-delta-analysis](pimalaya-delta-analysis.md) | — |
| [portfolio-gap-t1-5](portfolio-gap-t1-5.md) | — |
| [professional-infra-curated-context](professional-infra-curated-context.md) | — |
| [pulumi-agent-notes](pulumi-agent-notes.md) | — |
| [sso-engines-dev-prod-2026-11](sso-engines-dev-prod-2026-11.md) | Kanidm vs Authelia vs Authentik vs Keycloak: DeepSeek claim check + dev/prod usage; verdict keep feat/sso-authelia |
| [oidc-implementation-analysis-authelia](oidc-implementation-analysis-authelia.md) | OIDC deferral + Jellyfin/Roku edge exclusion: single-user household decisions (D1–D4) |
| [zola-evaluation](zola-evaluation.md) | — |
