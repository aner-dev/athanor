# Briar + Cwtch Deep Documentation — protocolos, threat models y fit homelab (2026-11-28)

> Pregunta: ¿vale la pena integrarlos como deployments del homelab, setapearlos en el host fuera del lab, o usarlos solo como clientes?
> Respuesta corta: **solo como clientes**. Briar no tiene clase server para k8s; su Mailbox es helper host-plane de un solo dueño. Cwtch tiene server self-hosteable (Go/Docker, sin Helm) pero sin federación/discovery/recovery; si algún día se necesita, va en host con ADR propio, no como "otro deployment". Simplex en `apps/simplex/` sigue cubriendo el caso general.

## 1. Briar

### 1.1 Arquitectura
P2P device-to-device, **sin servidor central**. El dispositivo solo se conecta a contactos y solo acepta contactos.
Transportes: Tor para larga distancia; WiFi/LAN, Bluetooth y drives removibles para cercanía/offline (Android completo; desktop sin Bluetooth).
Fuentes: https://briarproject.org/how-it-works/ , https://briarproject.org/manual/ , wiki `How-Briar-Connects-to-Contacts`.

Identidad: nickname + signing public key. Alta por QR presencial (BQP: commitment + códigos de confirmación, X25519/BLAKE2b) o link `briar://` remoto con **timeout 48 h**.
BRP deriva onion addresses por contacto desde claves compartidas. BTP da confidencialidad/integridad/autenticidad/forward secrecy/ofuscación pero **declara que no da anonimato/unlinkability/unobservability** — eso lo pone Tor como transporte. BSP es DTN store-and-forward por grupos (offers/requests/messages/acks con retransmisión).
Specs: `BQP/BHP/BRP/BTP/BSP.md` (raw master en `briar/briar`).

Social: grupos privados (solo el creador invita; si se va se disuelve), foros (cualquier miembro invita), blogs auto-compartidos con contactos; RSS importado vía Tor (solo Android).

**Mailbox:** buffer por usuario, no relay de red. Un solo dueño, pareado por QR, hidden service Tor, HTTP + bearer tokens, blobs cifrados en filesystem pero **contact list y metadata de mensajes en DB sin cifrar**. Non-goals: contactos relayando entre sí, extraños usándolo. Grupales requieren que el dueño esté online. Fuentes: wiki `Mailbox-Architecture`, `briar-mailbox/API.md`, `FAQ`, `briar-mailbox/README.md`.

`briar-headless`: API REST para **la cuenta de un solo peer** (`~/.briar`, bearer token), no transporte para terceros.

### 1.2 Privacidad / threat model declarado
Sitio: Tor evita que observadores sepan quién habla con quién; contact list cifrada localmente.
FAQ (cita textual): **"No. Briar does not conceal your identity from your contacts. It provides unlinkability but not anonymity."** Comparte con contactos: dirección Bluetooth, últimas cinco IPv4 LAN/puertos, IPv6 link-local y onion address. Solo contactos ven estado online. Sin multi-device, sin backup (conflicto con forward secrecy), iOS improbable.
Fuera de scope: **análisis de tráfico Tor, análisis de grafo social, metadata agregada, intersection attacks**. Grupos privados y alta remota "in scope but not yet analysed". Compromiso OS/hardware fuera de scope. Fuente: wiki `threat-model`, `FAQ`.
Auditoría citada: Cure53 2017 con fixes pre-release (`BRP-01-report.pdf`); FAQ menciona fondeo 2023 sin reporte hallado en páginas primarias.

### 1.3 Self-host vs cliente
Core = cliente. **No hay server/relay compartido desplegable.**
Self-hosteable real: Mailbox. Vías: Android 4.3+ spare (camino oficial), laptop/RPi, CLI Linux (sitio: x86_64; README documenta build aarch64 del jar). Docker se buildea de fuente (`Dockerfile`: Java 11, jar x86, `VOLUME /root`); no hay imagen publicada estable para pinnear a ciegas. Por ser onion service, **no requiere IP pública/VPS por diseño**.
Desktop = cliente Linux/Windows/macOS; sin Bluetooth, sin bridges Tor dedicados, sin RSS, sin disappearing messages, sin alta cercana; soporta Mailbox. Fuente: https://briarproject.org/download-briar-desktop/

### 1.4 Mantenimiento 2025-2026
- Android **1.5.24 (2026-10-30**, tag firmado, Tor 0.4.9.15); releases todo 2025-12 y 2026; master al 2026-11-26 (target SDK 37). Tags + `wikis/changelog`.
- Desktop: sitio **0.6.5-beta (2026-02-20)**; commits al 2026-08-16 dicen "Bump 0.6.6" sin tag 0.6.6 en API — ambigüedad release/sitio.
- Mailbox: última prod **1.0.9 (2024-08-07)** pero repo activo al 2026-11-27 (upgrade Tor 0.4.9.15, fix QR CLI); CLI sin tag visible.
- **Maintenance mode declarado 2026-07-09** (https://briarproject.org/news/2026-maintenance-mode/): solo fixes esenciales. Como infra es liability de ciclo de vida.

## 2. Cwtch

### 2.1 Arquitectura
Todo el tráfico inter-nodo sobre **Tor v3 onion services**; `openprivacy/connectivity` gestiona el daemon Tor (claves onion pasan al proceso Tor, riesgo parcialmente mitigado). Fuente: `connectivity.html`.
Tapir ("Tiny Anonymous Peer", reemplazo de canales Ricochet): identidad ed25519 onion **persistente o efímera**, connection pool, applications/capabilities (Transcript → 3DH Auth → Token/PrivacyPass). Repo `tapir` v0.6.0.
1:1: ambos online, uno hospeda el onion; auth prueba posesión de long-term key, deriva session key efímera, **offline deniable**. Fuente: `cwtch-overview.html`.
Grupos: `Group Key` aleatoria + Server elegido → `Group Identifier` en invite; clientes descargan **todos** los mensajes y filtran por descifrabilidad; firma sobre group id/server/message. El server se trata como inbound peer; clientes conectan con identidad **efímera** en pool separado. Fuentes: `groups.html`, `tapir.html#ephemeral-connections`.
Trust de server = key bundles firmados (onion message board + onion token service + clave PrivacyPass) importados con **TOFU**, sin registro global. Fuente: `key_bundles.html`.

### 2.2 Privacidad / threat model declarado
Meta: proteger quién/dónde/cuándo/cómo/qué y correlación (relaciones, cliques, pattern-of-life); asume cifrado irrompible, scope a metadata. Sin defensa contra acceso físico. Fuente: `risk.html`.
Claims de server: sin identidades de participantes sin colusión de miembros, sin contenido, sin distinguir grupos; sin asunciones de no-colusión entre servers, sin verificación third-party. Fuente: `docs.cwtch.im/security/components/cwtch/server/`.
**Residual explícito:** PIR naive ("server sends everything, peers sift"); el server puede correlacionar firmas de mensajes únicos entre sesiones; dos confounders (connection refresh, full resync) acotan pero **no eliminan** — "we still cannot provide full metadata-resistance".
Otros gaps: misrepresentation (sin registro global; solo pubkey completa es absoluta), leak de group key "impossible to mitigate fully", miembros coludidos pueden censurar (detectable vía message tree/gossip), invite malicioso / file-download DoS fixeado en 1.17.2. Fuentes: `risk.html`, `groups.html`, `docs.cwtch.im/changelog/`.

### 2.3 Self-host vs cliente
**Ambos.** Server separado en `cwtch.im/server` (fetch directo dio 404 vía herramienta; evidencia vía página Gitea indexada, `pkg.go.dev/git.openprivacy.ca/cwtch.im/server` v1.7.0 con `serverConfig.json`/encrypted config, y Docker Hub `openpriv/cwtch-server` → `docker run ... -v /var/lib/cwtch/server01:/var/lib/cwtch --restart always`). **Sin artefacto Helm/k8s observado.**
Correr un server ≠ federación: no hay "red Cwtch", servers untrusted/discardable; **server discovery es research abierto**, uptime/retención los define el host y mensajes dropeados se detectan pero **no se recuperan**; el costo de ancho de banda escala con grupos aunque estén idle. Fuentes: `open-questions.html`, `blog/cwtch-1-17/`, `server.html`.
**Hybrid Groups (experimental, 1.17.x):** usa infra *trusted*, el host ve mensajes/metadata; hosteable desde desktop, daemon standalone "upcoming" — no tratar como GA.
Clientes: Android APK + Play (patrons), Windows installer firmado, Linux tar/deb/APT, macOS DMG, **sin iOS**; Tor embebido por plataforma, Android en foreground service. Fuentes: `download/`, `cwtch-ui`, `android.html`.

### 2.4 Mantenimiento 2025-2026
UI **v1.17.2 (2026-10-02)** security-fix (Tor 0.4.9.13); 1.17.1 (2026-09-01) Hybrid Groups; 1.16.1/2/3 (2025-09/10), 1.15.5 (2025-02-18). Core **v0.32.1 (2026-09-24, pre)**, v0.31.0 2026-08-31. Proyecto activo, no abandonado. Nota repo: claim local previo "Cwtch is the Go implementation with no servers" (`2026-11-27-messaging-privacy-ssot-hated-one.md:135`) quedó stale — hoy hay server + Docker.

## 3. Comparativa vs Simplex (tu deployment)

Estado Simplex (S3): `apps/kustomization.yaml:41` ya adopta `./simplex/production/` → `../base`. Base: smp, xftp, CNP, ESO, dos probes, alerts (`base/kustomization.yaml:11-18`). ChartRef `app-template`, imágenes v7.1.0 pineadas, VIPs estáticas `.246:5223` / `.247:8443`, Longhorn `strict-local` (smp) / `distributed` (xftp), CNP L4 crudo 5223/8443/443, ESO → OpenBao, probes TCP blackbox. Namespace `apps` zone + `metrics-scrape`. Local: relay compra custodia (E0) y vende mezcla de metadata; tailnet-only, password compartido sin revocación por amigo (ADR-157).

| Eje | SimpleX | Briar | Cwtch |
|---|---|---|---|
| Privacidad/anonimato | Sin IDs; colas unidireccionales; contactos en device; Tor opcional como overlay | Tor por defecto oculta quién-habla-con-quién; mesh local; lista cifrada en device | Tor v3 todo; E2EE; metadata-resistant sobre infra untrusted |
| Seguridad | PQ double ratchet; Trail of Bits 22/24/26 | Threat model con links totalmente monitoreados; sin takedown central; maintenance 2026-07 | Sin registro global → misrep; físico fuera de scope; spam parcial |
| Usabilidad | Apps empaquetadas; linked-device; fricción = llave tailnet (ADR-157) | Batería/datos altos; alta difícil; desktop beta con gaps | Onion 56 chars; ambos-online primer contacto; costo Tor-only + bandwidth móvil |
| Multi-device | Sí controlado (móvil autoritativo; mismo perfil en N devices no) | No (backlog #110) | Sin evidencia primaria |
| Dependencia server | Relays S&F requeridos; self-hosteable | Sin server; Mailbox opcional de un dueño | Peer onion directo; grupos sobre servers untrusted |
| Auditoría | ToB 22/24/26 | Cure53 2017 | Handbook + fixes 1.17.2 |

El "mejor por lejos" de Hated One es E3 secundario (proveedores, eje Tor/detectabilidad), no superioridad blanket ni argumento para workloads k8s extra (§1–4 del SSOT local).

## 4. Fit homelab — veredictos

- **SimpleX: Covered locally.** Ya desplegado. Relays extra solo bajo trigger distinto (revocación por amigo bloqueada por password compartido, o mezcla multi-operador deliberada).
- **Briar: cliente + helper host-plane, no k8s.** Sin clase server. Mailbox = Android spare o CLI/Docker en host, siempre-on, un dueño. Maintenance mode + sin backups = liability como infra.
- **Cwtch: cliente por defecto.** Group server self-hosteable (Go/Docker, sin chart) pero Tor-onion sin evidencia OCI/Helm publicable; si se adopta es **nuevo lane + ADR**, no "un deployment más". Trigger ausente.

Fórmula ROI (sin medidas inventadas): *deploy extra iff (frecuencia trigger insatisfecho × valor/evento) > (operación + onboarding + exposición)*.
- Simplex extra: revocación por amigo o mixing multi-operador (hoy rechazado/sin resolver).
- Briar: solo si mesh offline/blackout es requisito real **y** los contactos instalan Briar; costo = device 24/7 + onboarding + riesgo maintenance.
- Cwtch: solo si anonimato del vínculo es requisito y camino Tor-only aceptable; group server solo si se necesita hostear grupo.

## 5. Preguntas abiertas
1. Cwtch multi-device/transferencia de perfil a v1.17.2: sin evidencia primaria.
2. Cwtch server: ¿imagen OCI oficial y chart? Repo directo 404 vía tool; solo README indexado.
3. Mailbox bajo maintenance mode y hardware spare disponible.
4. Contactos dispuestos a instalar Briar/Cwtch — experiencia lado-amigo sin medir (ADR-157).
5. ¿Se necesita hostear grupos (vs 1:1)? Sin evidencia de demanda.

## 6. Fuentes
Briar: how-it-works, manual, download desktop/mailbox, news 2023-mailbox y 2026-maintenance-mode, specs BQP/BHP/BRP/BTP/BSP, wikis Mailbox-Architecture/FAQ/threat-model/How-Briar-Connects, `briar-headless/README`, `briar-mailbox/API.md/Dockerfile/README/Changelog`.
Cwtch: cwtch.im, docs.cwtch.im (download/changelog/blog 1-17/security server), handbook openprivacy (connectivity, overview, groups, key_bundles, risk, ui, open-questions, server), repos `tapir` v0.6.0 / `cwtch-ui` / `server`, Docker `openpriv/cwtch-server`, pkg.go.dev `cwtch.im/server`.
Simplex: `simplex.chat/docs/{simplex,server,guide/linked-devices,business}`, `llms.txt`.
Local: `apps/simplex/base/`, `apps/kustomization.yaml:41`, `docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`, `docs/adr/157-friend-onboarding-tailnet-only.md`, `docs/guides/simplex-relay.md`, `docs/research/simplex-relay-workload-analysis.md`.
