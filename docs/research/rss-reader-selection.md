# Research: selección del lector RSS (Miniflux vs resto)

Fecha: 2026-11-21. Estado: VEREDICTO — Miniflux titular, FreshRSS único relevo serio, CommaFeed tercero.
Origen: prompt del operador (2026-11-21) + scout multi-fuente sobre docs primarias + spot-check propio. Los números de footprints son *vendor claims* salvo indicación contraria; no hay benchmarks independientes ni lecturas de cluster live.

## 1. Resumen ejecutivo

**Miniflux es el mejor default para este homelab.** No gana por ser el nombre que el operador conocía: gana porque encaja con las restricciones ya escritas del repo (OIDC interno, CNPG/Barman, egress CNP explícito, ntfy como sink) y porque su release 2.3.5 tiene hardening verificable. El costo es PostgreSQL obligatorio y un chart de comunidad a vendorizar.

FreshRSS es el relevo si algún día se quiere un lenguaje de queries/XPath más agresivo y multiusuario con SQLite, aceptando la superficie PHP y la trampa de `trusted_sources` (un proxy mal protegido entrega admin). CommaFeed queda tercero: buen binario nativo y APIs, pero OIDC no verificado y JVM a tunear.

## 2. Qué es RSS (corrección conceptual)

RSS/Atom **no es una capa de software que optimiza noticias**: es un formato/protocolo pull descentralizado. La capa de software es el **agregador**. Lo que RSS aporta:

- desacople productor/consumidor y portabilidad real vía **OPML**;
- privacidad: el servidor propio hace el fetch, sin perfilado third-party;
- señal/ruido controlable por curaduría de fuentes y reglas;
- archivo local: el activo lifespan-oriented.

Lo que RSS **no** aporta solo: descubrimiento, deduplicación, resúmenes, jerarquización ni verificación. Eso va encima: filtros + full-text + capa AI opcional. **El lector es reemplazable; el OPML y el archivo no.**

## 3. Requisitos que deciden

Del prompt, verbatim: «Filtrado, performance, privacidad, seguridad, etc.» y «lifespan oriented no corto o mediano plazo sino para toda mi vida».

Del homelab (evidencia file/cached):

| Restricción | Evidencia |
| --- | --- |
| Apps privadas, Tailnet + Authelia, sin exposición pública | `docs/conventions/website-exposure.md:16-17`; ADR-119:21-28 |
| Secretos en OpenBao vía ESO; nunca SOPS bajo `apps/` | ADR-088:27-29; ADR-032 |
| Postgres canónico → CNPG + `longhorn-postgres` + Barman | ADR-023/047/052 |
| `athanor-media` ya nombra “Miniflux assets” | `docs/adr/047-rustfs-s3-buckets-naming-convention.md:17` |
| ntfy ya enruta apps tipo Miniflux a `athanor-services` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:56` |
| Chart: vendor si existe, else app-template, raw solo con reason | ADR-113:13; `AGENTS.md:44` |
| DNS egress es global (CCNP), nunca por workload | ADR-037 |

No existe workload, ODD task ni ADR de lector RSS en `apps/`, `odd/tasks/` ni `docs/adr/`.

## 4. Candidatos evaluados

| Candidato | Veredicto corto |
| --- | --- |
| **Miniflux** | Titular. Go single binary + Postgres, OIDC genérico, OPML/REST/Fever/GReader, full-text, 25+ sinks, `/metrics` opt-in. |
| **FreshRSS** | Relevo. AGPL, PHP, PG/SQLite/MySQL, XPath + WebSub + queries, OIDC, SSRF bloqueado por defecto. Surface PHP y proxy-trust footgun. |
| **CommaFeed** | Tercero. Quarkus/React, H2/PG/MySQL, REST + Fever + GReader, `block-local-addresses=true`, push. OIDC no verificado; JVM a tunear. |
| **Tiny Tiny RSS** | Fallback plugin-rich. Proyecto original retirado 2025-11-01; fork comunitario activo. DB/OIDC/API a re-verificar antes de adoptar. |
| **Selfoss** | Minimalista. PHP + SQLite, OPML solo import, mantenimiento de una persona. Sin evidencia de OIDC/API. |
| **FeedHQ** | Descartado: Django + Postgres + Redis + Elasticsearch → pesado para single-node. |
| **RSSHub / rss-bridge** | No son lectores, son generadores de feeds. Solo detrás del lector y con egress aislado. |
| **Feedly / Inoreader / NewsBlur / Feedbin / BazQux** | Contraste cloud: pierden portabilidad y privacidad; útiles solo como fuente alimentada vía API, nunca como backbone. |
| **Newsboat / NetNewsWire / Unread / Reeder** | Clientes, no agregadores. Encajan *encima* de Miniflux vía Fever/GReader/REST. |

## 5. Comparación por criterio

| Criterio | **Miniflux** | FreshRSS | CommaFeed | TT-RSS / Selfoss | Cloud |
| --- | --- | --- | --- | --- | --- |
| **Filtrado** | regex include/exclude, CSS scraper, full-text Postgres | XPath, queries propias, WebSub, OPML reshare | reglas auto-mark, REST/Fever/GReader | plugins (TT-RSS); mínimo en Selfoss | ranking opaco, no auditable |
| **Performance** | Go binario único; “pocos MB” es *vendor claim* | PHP; claim de Pi con 150 feeds <1s, *vendor claim* | Quarkus nativo, guía `-Xmx256m` | PHP variable | N/A (fuera de control) |
| **Privacidad** | self-host, OPML portable, fetch a red privada off por defecto | self-host; allowlist interna configurable | `block-local-addresses=true` default | self-host | perfiles third-party |
| **Seguridad** | 2.3.5: SSRF IPv6 6to4, cookies por feed, XFF, SBOM; OIDC + passkeys | SSRF bloqueado default, **pero proxy confiado = admin** | SSRF default block; requiere `session.encryption-key` estable | historial mixto / fork activo | confianza contractual |
| **Integración** | 25+ sinks (ntfy/Matrix/Telegram), webhooks, `/metrics` opt-in | mobile API + CLI | push notifications; ntfy vía release 7.5.3 | plugins | APIs cerradas/limitadas |
| **K8s fit** | chart de la comunidad `gabe565` → vendorizar/app-template | sin Helm oficial observado | JVM → tunear recursos | Docker-first | N/A |
| **Costo operativo** | un Postgres + un binario | stack PHP | JVM + tuning | mantenimiento manual | suscripción |

## 6. Por qué gana Miniflux

1. **Encaje de seguridad**: `OAUTH2_PROVIDER=oidc`, `DISABLE_LOCAL_AUTH`, passkeys y `TRUSTED_REVERSE_PROXY_NETWORKS` explícito; 2.3.5 corrigió bypass SSRF vía direcciones IPv6 6to4, scope de cookies por feed y spoofing de `X-Forwarded-For`, y añadió SBOM/provenance a las imágenes.
2. **Encaje de datos**: PostgreSQL es requisito, no opción — eso es una feature acá porque ya existe el carril CNPG + Barman a `athanor-backups`. Assets ya están previstos en `athanor-media` (ADR-047:17).
3. **Encaje de observabilidad**: `/metrics` existe pero está apagado por defecto (`METRICS_COLLECTOR=1`, `METRICS_ALLOWED_NETWORKS` default `127.0.0.1/8`). Se enciende y se mide; no se asume.
4. **Encaje de salida**: sinks ntfy/Matrix/Telegram + REST/Fever/Google Reader permiten TUI/móvil y un futuro pipeline AI sin reescribir el core.
5. **Ya es el default implícito de la casa**: lo nombran el routing de ntfy y la taxonomía de buckets antes de que exista el deployment.

## 7. Aterrizaje en el homelab (veredicto por decisión)

| Decisión | Veredicto | Evidencia |
| --- | --- | --- |
| Exposición | internal-only, Tailnet + Authelia | `website-exposure.md:16-17`, ADR-119 |
| Secretos | ESO + OpenBao para OIDC client secret; no SOPS en `apps/` | ADR-088, ADR-032 |
| Storage | Postgres → `longhorn-postgres` + Barman; assets → `athanor-media` | ADR-023/047/052 |
| Observability | `METRICS_COLLECTOR=1` + `VMServiceScrape`; stdout; sin traces; dashboard o “no dashboard — reason” | docs Miniflux + `workload-decision-review` |
| Chart | vendor chart de comunidad o app-template | ADR-113 |
| Imagen | tag exacto + digest; nunca `:latest` | ADR-009/015 |
| Red | CNP de egress explícito; fetch a red privada off | ADR-037 |

Proveniencia: todo **file/cached**. Ningún veredicto de red se llama “reachable” sin el gate live (`/targets` UP + hubble sin drops).

## 8. Fact-check del prompt

| Claim del operador | Veredicto |
| --- | --- |
| «RSS que parece ser esa software layer para la optimización de News» | Parcial: RSS es formato/protocolo; la capa software es el agregador. Corregido en §2. |
| «miniflux… el que conozco y el que más escuché» | No es argumento de decisión. Se evaluaron 9 alternativas; Miniflux gana por evidencia, no por familiaridad. |
| «multi-scouring research de todos los enchain disponibles» | Ejecutado sobre agregadores self-host, bridges, cloud y clientes, con fuentes primarias. |
| «no necesariamente tiene que ser si o si era elegido» | Respaldado: FreshRSS es relevo explícito con trigger (queries/XPath + multiusuario). |

## 9. Lo que queda abierto

- Sin benchmarks independientes de memoria/CPU para ningún candidato; todo footprint es auto-reportado.
- Fecha exacta del release 1.30.4 de FreshRSS no extraída.
- OIDC de CommaFeed no verificado en docs primarias.
- Estado de DB/OIDC/API del fork actual de TT-RSS sin re-verificar.
- Sin chart oficial para los demás candidatos; sin datos live de cluster.

## 10. Fuentes

- [Miniflux configuration](https://miniflux.app/docs/configuration.html) — OIDC, `DISABLE_LOCAL_AUTH`, `METRICS_COLLECTOR`, `TRUSTED_REVERSE_PROXY_NETWORKS`.
- [Miniflux 2.3.5](https://miniflux.app/releases/2.3.5.html) — hardening SSRF/cookies/XFF, SBOM.
- [FreshRSS access control](https://freshrss.github.io/FreshRSS/en/admins/09_AccessControl.html) — SSRF default block, trusted-proxy warning, OIDC.
- [CommaFeed documentation](https://athou.github.io/commafeed/documentation) — `block-local-addresses=true`, push notifications.
- Repos primarios observados: `miniflux/v2`, `FreshRSS/FreshRSS`, `Athou/commafeed`, `tt-rss/tt-rss`, `fossar/selfoss`, `FeedHQ/feedhq`, `DIYgod/RSSHub`, `RSSBridge/rss-bridge`, `newsboat/newsboat`, `brentsimmons/NetNewsWire`.
