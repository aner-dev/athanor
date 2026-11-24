# Research: selección del lector RSS (Miniflux vs resto)

Fecha: 2026-11-21. Estado: VEREDICTO — Miniflux titular, FreshRSS único relevo serio, CommaFeed tercero.
Origen: prompt del operador (2026-11-21) + scout multi-fuente sobre docs primarias + spot-check propio + segunda pasada curada (2026-11-21) sobre candidatos periféricos, vehículo de chart y transporte de fetch, con evidencia en §§11-13. Los números de footprints son *vendor claims* salvo indicación contraria; no hay benchmarks independientes ni lecturas de cluster live.

## 1. Resumen ejecutivo

**Miniflux es el mejor default para este homelab.** No gana por ser el nombre que el operador conocía: gana porque encaja con las restricciones ya escritas del repo (OIDC interno, CNPG/Barman, egress CNP explícito, ntfy como sink) y porque su release 2.3.5 tiene hardening verificable. El costo es PostgreSQL obligatorio y articular el deployment sobre la base ya construida del repo: la decisión de vehículo es bjw-s app-template con un pin compartido y revisado, no vendorizar un chart de comunidad (§12).

FreshRSS es el relevo si algún día se quiere un lenguaje de queries/XPath más agresivo y multiusuario con SQLite, aceptando la superficie PHP y la trampa de `trusted_sources` (un proxy mal protegido entrega admin). CommaFeed queda tercero: buen binario nativo y APIs, pero OIDC confirmado ausente (issue #2202, feature request abierta) y JVM a tunear.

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
| Postgres canónico → CNPG + `longhorn-strict-local` + Barman (ADR-145) | ADR-145/047/052 |
| `athanor-media` ya nombra “Miniflux assets” | `docs/adr/047-rustfs-s3-buckets-naming-convention.md:17` |
| ntfy ya enruta apps tipo Miniflux a `athanor-services` | `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:56` |
| Chart: vendor si existe, else app-template, raw solo con reason | ADR-113:13; `AGENTS.md:48` |
| DNS egress es global (CCNP), nunca por workload | ADR-037 |

No existe workload ni ADR de lector RSS en `apps/` ni `docs/adr/`. La decisión queda registrada en `odd/tasks/rss-news-rationale.md` y en este research; al momento del relevamiento inicial tampoco existía ese ODD task.

## 4. Candidatos evaluados

| Candidato | Veredicto corto |
| --- | --- |
| **Miniflux** | Titular. Go single binary + Postgres, OIDC genérico, OPML/REST/Fever/GReader, full-text, 25+ sinks, `/metrics` opt-in. |
| **FreshRSS** | Relevo. AGPL, PHP, PG/SQLite/MySQL, XPath + WebSub + queries, OIDC, SSRF bloqueado por defecto. Surface PHP y proxy-trust footgun. |
| **CommaFeed** | Tercero. Quarkus/React, H2/PG/MySQL, REST + Fever + GReader, `block-local-addresses=true`, push. OIDC confirmado ausente (issue #2202); JVM a tunear. |
| **Tiny Tiny RSS** | Fallback plugin-rich. Repo canónico `tt-rss/tt-rss` no archivado (push 2026-11-21), GPL-3.0, PHP; PostgreSQL recomendado en wiki para Docker; OIDC sólo vía plugin separado `tt-rss-plugin-auth-oidc`. No desplaza el shortlist (§11). |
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
| **Seguridad** | 2.3.5: SSRF IPv6 6to4, cookies por feed, XFF, SBOM; OIDC + passkeys | SSRF bloqueado default, **pero proxy confiado = admin** | SSRF default block; requiere `session.encryption-key` estable; OIDC ausente (#2202) | historial mixto / fork activo | confianza contractual |
| **Integración** | 25+ sinks (ntfy/Matrix/Telegram), webhooks, `/metrics` opt-in | mobile API + CLI | push notifications; ntfy vía release 7.5.3 | plugins | APIs cerradas/limitadas |
| **K8s fit** | bjw-s app-template con pin OCI compartido + digest; chart `gabe565` descartado para este repo (§12) | sin Helm oficial observado | JVM → tunear recursos | Docker-first | N/A |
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
| Storage | Postgres → `longhorn-strict-local` + Barman (ADR-145); assets → `athanor-media` | ADR-145/047/052 |
| Observability | `METRICS_COLLECTOR=1` + `VMServiceScrape`; stdout; sin traces; dashboard o “no dashboard — reason” | docs Miniflux + `workload-decision-review` |
| Chart | bjw-s app-template con pin OCI compartido + digest; excepción documentada a la regla “vendor chart wins” (§12) | §12; ADR-113; `AGENTS.md:48` |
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

- La env/key por cookie de feed aparece sólo en release notes; no figura en la página de configuración actual: se mantiene como *claim* hasta verificarlo en la imagen fijada.
- El path exacto del código Go que ejecuta el GET (y cómo `ProxyFromEnvironment` alcanza cada feed) no fue re-verificado en esta pasada; el obstáculo de loopback con `HTTP_PROXY` ya tiene fix en 2.3.4 (§14), pero el path sigue sin re-verificar en la imagen fijada.
- El cruce entre proxy y SSRF necesita prueba live: no está demostrado que `FETCHER_ALLOW_PRIVATE_NETWORKS`, `FETCHER_ALLOW_PRIVATE_FEED_PROXY` e `INTEGRATION_ALLOW_PRIVATE_NETWORKS` sigan denegando red privada con proxy configurado (checklist completo en §14).
- El vehículo del sidecar tampoco está probado: el default Tor + gost HTTP CONNECT y el fallback Privoxy están decididos en §14, con DNS remoto y fail-closed como incógnitas abiertas.
- Sin acceso a cluster ni a red en esta ronda: ningún reachable, egress real ni pull a fuentes externas fue medido.

## 10. Fuentes

- [Miniflux configuration](https://miniflux.app/docs/configuration.html) — OIDC, `DISABLE_LOCAL_AUTH`, `METRICS_COLLECTOR`, `TRUSTED_REVERSE_PROXY_NETWORKS`.
- [Miniflux 2.3.5](https://miniflux.app/releases/2.3.5.html) — hardening SSRF/cookies/XFF, SBOM.
- [FreshRSS access control](https://freshrss.github.io/FreshRSS/en/admins/09_AccessControl.html) — SSRF default block, trusted-proxy warning, OIDC.
- [CommaFeed documentation](https://athou.github.io/commafeed/documentation) — `block-local-addresses=true`, push notifications.
- Repos primarios observados: `miniflux/v2`, `FreshRSS/FreshRSS`, `Athou/commafeed`, `tt-rss/tt-rss`, `fossar/selfoss`, `FeedHQ/feedhq`, `DIYgod/RSSHub`, `RSSBridge/rss-bridge`, `newsboat/newsboat`, `brentsimmons/NetNewsWire`.
- Candidatos periféricos (§11): [Nextcloud News API](https://api.github.com/repos/nextcloud/news); [Nextcloud app store](https://apps.nextcloud.com/apps/news); [Goodnews search](https://api.github.com/search/repositories?q=goodnews+rss+reader+in:name,description&sort=updated); [Follow/Folo](https://hysenlabs.com/projects/rssnext-folo); [FeedMe README](https://github.com/Seanium/FeedMe/blob/main/README.en.md); [Thunderbird RSS guide](https://blog.thunderbird.net/2022/05/thunderbird-rss-feeds-guide-favorite-content-to-the-inbox/); [BazQux](https://bazqux.com/); [BazQux FAQ](https://bazqux.com/faq); [BazQux API](https://github.com/bazqux/bazqux-api); [CommaFeed #2202](https://api.github.com/repos/Athou/commafeed/issues/2202); [tt-rss repo](https://api.github.com/repos/tt-rss/tt-rss); [tt-rss OIDC plugin](https://github.com/tt-rss/tt-rss-plugin-auth-oidc).
- Vehículo de chart (§12): [ArtifactHub gabe565/miniflux](https://artifacthub.io/api/v1/packages/helm/gabe565/miniflux); [Chart.yaml](https://raw.githubusercontent.com/gabe565/charts/main/charts/miniflux/Chart.yaml); [values.yaml](https://raw.githubusercontent.com/gabe565/charts/main/charts/miniflux/values.yaml); [historial del chart](https://api.github.com/repos/gabe565/charts/commits?path=charts%2Fminiflux&per_page=5); [PR #738](https://github.com/gabe565/charts/pull/738).
- Doctrina y ejemplos del repo (§12): `AGENTS.md:48`; `docs/adr/113-chart-vehicle-default.md:13`; `docs/conventions/chart-vehicle.md:6-16`; `docs/adr/065-retire-vendored-upstream-values.md:20-25`; vía nativa en `apps/linkding/base/repository-helm.yaml:1-9`, `apps/linkding/base/kustomization.yaml:7-8`, `apps/linkding/base/helm-release.yaml:11-15,25-36,52-70` y `apps/authelia/base/helm-release.yaml:11-15,28-45`; vía app-template en `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:10-17`, `apps/media/jellyfin/base/helm-release.yaml:11-18,232,274-290,343-360,411-415`, `apps/media/soularr/base/networking/cnp.yaml:10-11` y `docs/conventions/app-template-values-subset.md:11-30`.
- Transporte y anonimato (§13): [configuración Miniflux](https://miniflux.app/docs/configuration.html); [issue SOCKS5 #2007](https://github.com/miniflux/v2/issues/2007); [búsqueda WebSub](https://api.github.com/search/issues?q=repo%3Aminiflux%2Fv2+WebSub); repo: `apps/media/gost/base/helm-release.yaml:42-50,71-91`, `docs/research/youtube-egress-privacy.md:9-20,21-31`, `apps/media/qbittorrent/base/helm-release.yaml:32-43,89-129,145-166`, `apps/media/base/namespace.yaml:37-45`, `docs/guides/airvpn-activation-runbook.md:111-123,170-173`, `apps/media/jellyfin/base/networking/cnp.yaml:55-77`, `apps/media/bazarr/base/networking/cnp.yaml:73`.
- Veredicto upstream y fix (§14): [Miniflux #2007](https://github.com/miniflux/v2/issues/2007) (SOCKS5 con auth; duplicados #4364, #543, #1185, #1229, #343); [PR #4513](https://github.com/miniflux/v2/pull/4513) (cierra #4456, merge 2026-10-03); [release 2.3.4](https://github.com/miniflux/v2/releases/tag/2.3.4); [gost v2.12.0 README](https://github.com/ginuerzh/gost/blob/v2.12.0/README.md); [Privoxy FAQ](https://www.privoxy.org/faq/misc.html#TOR); [Tor check-for-leaks](https://support.torproject.org/little-t-tor/troubleshooting/check-for-leaks/); docs de gluetun de firewall/kill-switch (`upstream:faq/firewall.md`, citado en `docs/guides/arr-stack-standards.md:19`) y HTTP proxy integrado `:8888` (`apps/media/qbittorrent/base/helm-release.yaml:43,105-128,151-165,194`).
- Inventario de proxies (§14): `apps/media/gost/base/helm-release.yaml:31-56,57-70`, `apps/media/gost/base/networking/cnp.yaml:6-38`, `odd/tasks/arr-forward-proxy.md:61-65`, `apps/media/qbittorrent/base/networking/cnp.yaml:76-120`, `apps/media/base/namespace.yaml:36-52`, `apps/media/slskd/base/helm-release.yaml:111-120`, `hosts/vps-edge/haproxy.cfg.template:1-45`, `haproxy-edge.service:14-18`, `odd/tasks/haproxy-vps-edge.md:3-5,24-27`, `docs/guides/post-vps-headscale-operations.md:3`, `apps/forgejo/base/helm-release.yaml:442`, `apps/forgejo/README.md:5-6`, `docs/research/socks5-forward-proxy-reference.md:44-55`, `docs/adr/122-l7-dns-egress-standard.md:54-62,97-101`, `docs/adr/110-host-level-datapath-state-outside-gitops.md:20-22`, `apps/authelia/base/networking/in-cluster-issuer/deployment.yaml:1,53-60`, `apps/tiles/base/helm-release.yaml:28`, `docs/research/SOCKS-ROI-analysis.md:45-50`, `docs/guides/haproxy-vps-edge.md:71-72`, `docs/guides/egress-ip-privacy.md:31-32,82-86`; fuera del repo (sysadmin): `inventory.md:80`, `notes/2026-11-09-cryptocurrencies-infrastructure.md:28,43`, `docs/research/vpn-torrent-strategy.md:34,79`, `skills/anonymity-audit/references/network-path-gate.md:19-25`.

## 11. Candidatos periféricos curados (segunda pasada)

El shortlist no cambia: **Miniflux > FreshRSS > CommaFeed**. Ningún periférico lo desplaza. Salvo marca explícita, los hechos son observados en fuente primaria; las afirmaciones de terceros van marcadas como *claim*.

| Candidato | Veredicto | Evidencia |
| --- | --- | --- |
| Nextcloud News | Descartado como núcleo: app AGPL-3.0 con REST, pero es un plugin dentro de un hub Nextcloud (costo PHP+DB); sin evidencia primaria de OIDC. `nextcloud/feeds` no resolvió. | [API repo](https://api.github.com/repos/nextcloud/news); [app store](https://apps.nextcloud.com/apps/news) |
| Goodnews | Sin servidor Docker mantenido con API/filtros: las búsquedas resolvieron a proyectos desktop/Android no relacionados. | [búsqueda GitHub](https://api.github.com/search/repositories?q=goodnews+rss+reader+in:name,description&sort=updated) |
| Follow / followapp.at | Sin evidencia primaria: falló la obtención por DNS. Folo (sucesor-shaped; *claim* de terceros de suite AGPL) es client-centric. | [Folo](https://hysenlabs.com/projects/rssnext-folo) |
| FeedMe (Seanium) | No es lector: generador estático/Docker con resúmenes LLM; sin superficie OIDC, filtros ni API. | [README](https://github.com/Seanium/FeedMe/blob/main/README.en.md) |
| Thunderbird RSS nativo | Cliente, no agregador: sin estado compartido, OIDC ni API. Puede pararse *encima* de Miniflux vía GReader/Fever. | [guía Thunderbird](https://blog.thunderbird.net/2022/05/thunderbird-rss-feeds-guide-favorite-content-to-the-inbox/) |
| BazQux | Cloud-only con API GReader-compatible; viola el objetivo self-host/privacidad. Precios $30/$50 por año o $249 pago único son *vendor claim*. | [sitio](https://bazqux.com/); [FAQ](https://bazqux.com/faq); [API](https://github.com/bazqux/bazqux-api) |
| Feedly | Contraste cloud sin cambios: sin nueva evidencia primaria en esta pasada; se mantiene §4. | Sin URL nueva; §4 |
| CommaFeed (recheck) | OIDC confirmado ausente: issue #2202 es feature-request abierta, actualizada 2026-10-28. Tercero se mantiene. | [issue #2202](https://api.github.com/repos/Athou/commafeed/issues/2202) |
| Tiny Tiny RSS (recheck) | Repo canónico no archivado, push 2026-11-21, GPL-3.0, PHP; PostgreSQL recomendado en wiki para Docker; OIDC sólo con plugin separado. Insuficiente para cambiar ranking. | [repo](https://api.github.com/repos/tt-rss/tt-rss); [plugin OIDC](https://github.com/tt-rss/tt-rss-plugin-auth-oidc) |

## 12. Vehículo de chart: ¿chart de comunidad o app-template?

**Pregunta.** ADR-113 y `docs/conventions/chart-vehicle.md:6-16` dicen que si el vendor publica chart, se usa la vía nativa; `AGENTS.md:48` y `docs/adr/113-chart-vehicle-default.md:13` son la doctrina. `docs/adr/113-chart-vehicle-default.md:3` marca ese ADR como `Proposed`: la excepción se registra contra doctrina propuesta y se promueve a ADR cuando pase a ser vinculante. `docs/adr/065-retire-vendored-upstream-values.md:20-25` aclara que “vendorizar” es fijar el pin y ejecutar `helm show values` en runtime, no copiar values al repo. Acá existe chart, así que la doctrina por defecto **permitiría** `gabe565/miniflux`; elegir otra cosa es una excepción y se registra como tal.

**Observaciones del chart `gabe565/miniflux` (file/cached, sin cluster):**

- chart 0.9.2 / appVersion 2.2.5, publicado 2025-02; sin maintainers declarados en `Chart.yaml`; ArtifactHub `official:false`, `verified_publisher:true`; source `github.com/miniflux/v2`.
- dependencias: `bjw-s/common` 1.5.1 + Bitnami PostgreSQL 14.0.5.
- values: `image.repository`/`tag`/`pullPolicy`, **sin clave `digest`**; `postgresql.enabled:true` con `postgresql.persistence.enabled:false`; `serviceMonitor.main.enabled:false` (`allowedNetworks` `127.0.0.1/8`); `ingress.main.enabled:false`; env genérico acepta `OAUTH2_*` pero no `_FILE` ni knob OIDC específico.
- probes, `podSecurityContext`, `securityContext`, persistencia e ingress vienen de la librería `common` en commit `a081de5`; no hay PVC de Miniflux de primera clase ni knob de CNP por workload.
- último commit del chart 2025-02-19; PR #738 para subir a app 2.2.16 sigue abierta (creada 2025-02, actualizada 2026-01).

Fuentes: [ArtifactHub](https://artifacthub.io/api/v1/packages/helm/gabe565/miniflux), [Chart.yaml](https://raw.githubusercontent.com/gabe565/charts/main/charts/miniflux/Chart.yaml), [values.yaml](https://raw.githubusercontent.com/gabe565/charts/main/charts/miniflux/values.yaml), [historial](https://api.github.com/repos/gabe565/charts/commits?path=charts%2Fminiflux&per_page=5), [PR #738](https://github.com/gabe565/charts/pull/738).

**Base comparable del repo:** la vía nativa existe y funciona cuando el chart es mantenido — `apps/linkding/base/repository-helm.yaml:1-9` incluido por `apps/linkding/base/kustomization.yaml:7-8`, con `apps/linkding/base/helm-release.yaml:11-15,25-36,52-70` (chart 3.0.0, probes, PVC externa `longhorn-strict-local`, `secretRef`); `apps/authelia/base/helm-release.yaml:11-15,28-45` (chart oficial, CRD class 3, `securityContext` hardening, secret como archivo). La vía app-template ya tiene dueño único: `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml:10-17` fija OCI 5.3.0 + digest; `apps/media/jellyfin/base/helm-release.yaml:11-18,232,274-290,343-360,411-415` muestra digest, probes HTTP propios, PVC con `helm.sh/resource-policy: keep` + label Longhorn y volumen de secreto; `apps/media/soularr/base/networking/cnp.yaml:10-11` mantiene el CNP como archivo standalone; `docs/conventions/app-template-values-subset.md:11-30` prohíbe renderizar CNPs desde values.

**Costo de cada camino:**

| Eje | Costo de la vía nativa (`gabe565/miniflux`) | Costo de la vía bjw-s app-template |
| --- | --- | --- |
| Identidad de imagen | El values no expone `digest`: hay que mirror/patch el chart para fijarlo, o aceptar sólo tag. | Digest explícito en el values del workload, apoyado en el pin OCI compartido y revisado. |
| Base de datos | Trae Bitnami PostgreSQL con persistencia desactivada: hay que desactivarlo y además responder por qué no CNPG. | PostgreSQL queda fuera del vehículo: CNPG + Barman siguen siendo el carril canónico (ADR-145/047/052). |
| Secretos y OIDC | Env genérico sin `_FILE` ni knob OIDC; el contrato del chart no cubre ESO file/env. | Secretos por ESO en archivo/env, con `OAUTH2_*_FILE` cuando corresponda. |
| Red y observabilidad | Sin CNP por workload; `serviceMonitor` default off y restringido a loopback. | CNP standalone con FQDN explícitos y scrape como contrato, sin key `networkpolicies`. |
| Mantenimiento | Auditar un chart de 2025-02, su dependencia `common` y un PR abierto desde entonces; además resolver el pin de imagen. | Autoría y schema-check de values propios, y mantener manualmente los env-keys en cada upgrade. |
| Doctrine fit | Es el default de ADR-113: no necesita excepción. | Requiere dejar registrada la excepción a “vendor chart wins” acá (y promoverla a ADR si pasa a ser vinculante). |

**Excepción a ADR-113 y veredicto.** La excepción no es “el chart es malo”: es que para **este** homelab el chart resolvería mal cuatro cosas que ya tienen dueño — digest de imagen, PostgreSQL canónico, secretos ESO y CNP por workload — y además viene con un ciclo de publicación detenido en 2025-02. El costo de app-template es explícito y local: escribir values, pasar el schema-check y seguir los env-keys de Miniflux en cada bump. **Veredicto: bjw-s app-template**, con un solo pin compartido/revisado, digest explícito, PostgreSQL en CNPG, CNP por workload y secreto vía ESO. No se vendoriza el chart ni se copian sus values; se documenta la desviación de ADR-113 con estas razones.

## 13. Anonimato y transporte de fetch (HTTP GET pull)

**Veredicto corto.** Miniflux sigue siendo un lector **pull**: RSS se obtiene con HTTP GET. El anonimato, si se persigue, cambia *desde dónde* salen esos GET, no el modelo. WebSub no altera el diseño: los issues #639 (abierto) y #176 (cerrado) no se traducen en env de WebSub en la documentación actual. Se mantiene `POLLING_FREQUENCY=60m`, `BATCH_SIZE=100`, `POLLING_SCHEDULER=round_robin` y los `HTTP_CLIENT_*`; el archivo completo (`full-text` + OPML) sigue siendo el activo local — la “historia completa” que importa no depende del transporte.

**Nombres y defaults exactos** ([configuration](https://miniflux.app/docs/configuration.html)):

| Variable | Default | Efecto observado |
| --- | --- | --- |
| `HTTP_PROXY` / `HTTPS_PROXY` | unset | Aplica a **todas** las requests salientes; Go `ProxyFromEnvironment` iguala por scheme y honra `NO_PROXY` (acepta lowercase); localhost bypass. |
| `HTTP_CLIENT_PROXY` | empty | Sólo se usa cuando el feed tiene activado “Fetch via proxy”; ejemplo de docs `http://127.0.0.1:8888`. |
| `HTTP_CLIENT_PROXIES` | empty | Lista separada por comas para rotación de proxies. |
| `HTTP_CLIENT_TIMEOUT` | 20s | Timeout del cliente HTTP de fetch. |
| `HTTP_CLIENT_MAX_BODY_SIZE` | 15 MiB | Tope de cuerpo descargado. |
| `HTTP_CLIENT_USER_AGENT` | empty | User-Agent del fetch. |
| `MEDIA_PROXY_MODE` | `http-only` | Modo del **media proxy** (`all`/`none`): reescribe URLs de medios, **no es transporte de fetch**. |
| `MEDIA_PROXY_RESOURCE_TYPES` | `image` | Tipos de recurso que pasan por el media proxy. |
| `MEDIA_PROXY_HTTP_CLIENT_TIMEOUT` | 120s | Timeout propio del media proxy. |
| `MEDIA_PROXY_CUSTOM_URL` | empty | URL externa del media proxy. |
| `MEDIA_PROXY_PRIVATE_KEY` | random per restart | Clave de firma: se genera en cada arranque y cambia las URLs proxificadas; si se fija, debe vivir en OpenBao/ESO. |
| `FETCHER_ALLOW_PRIVATE_NETWORKS` | disabled | Bloqueo SSRF para fetch. |
| `FETCHER_ALLOW_PRIVATE_FEED_PROXY` | disabled | Bloqueo del feed proxy privado. |
| `INTEGRATION_ALLOW_PRIVATE_NETWORKS` | disabled | Bloqueo SSRF de integraciones. |
| `OAUTH2_PROVIDER` | — | `oidc` para el proveedor interno. |
| `OAUTH2_OIDC_DISCOVERY_ENDPOINT` | — | URL de discovery; **no** llevar `.well-known`. |
| `OAUTH2_CLIENT_ID[_FILE]` / `OAUTH2_CLIENT_SECRET[_FILE]` | — | Variantes `_FILE` para secretos montados por ESO. |
| `OAUTH2_REDIRECT_URL` | — | Redirect registrado en Authelia. |
| `OAUTH2_USER_CREATION` | disabled | No crear usuarios por defecto desde OIDC. |
| `DISABLE_LOCAL_AUTH` | `false` | Apagar auth local sólo con OIDC probado. |
| `TRUSTED_REVERSE_PROXY_NETWORKS` | empty | Explícito si hay proxy delante; no asumir XFF. |

**SOCKS5 y por qué HTTP CONNECT.** El mantenedor dice literalmente “Socks proxy and authentication are not implemented” ([issue #2007](https://github.com/miniflux/v2/issues/2007), abierta, comentario 2026-03); `socks5://` falla con “Invalid proxy URL” en el discovery de feeds (#4364, duplicado cerrado). Go `Transport` puede hablar `socks5h://` en código, pero `ProxyFromEnvironment` no; `ALL_PROXY`/torsocks no son confiables para Go. Por lo tanto, si se quiere Tor u otra salida, el sidecar debe ofrecer **HTTP CONNECT** (Tor→privoxy, o gost) y Miniflux debe apuntar a él con `HTTP_PROXY`, no con SOCKS5 nativo.

**Evidencia en el repo.** `apps/media/gost/base/helm-release.yaml:42-50,71-91` ya expone HTTP CONNECT `:8888` + SOCKS5 `:1080`, pero sale por la misma IP residencial: no gana anonimato (`docs/research/youtube-egress-privacy.md:9-20,21-31`). `apps/media/qbittorrent/base/helm-release.yaml:32-43,89-129,145-166` muestra el shape de kill-switch con gluetun, sin proveedor y con `replicas:0`; `apps/media/base/namespace.yaml:37-45` es la excepción PSS; `docs/guides/airvpn-activation-runbook.md:111-123,170-173` son las compuertas de compra/activación, sin atajos de world-lane. Los CNP de `apps/media/jellyfin/base/networking/cnp.yaml:55-77` y `apps/media/bazarr/base/networking/cnp.yaml:73` enumeran FQDN, nunca `world` en blanket; `docs/conventions/app-template-values-subset.md:27-30` mantiene el CNP fuera de values. **Probado:** no hay credenciales VPN, existe el shape de kill-switch y existe el shape de proxy gost. **Pendiente:** túnel, Tor y cualquier pull real a través del proxy.

**Tradeoffs.** La IP residencial suele tener mejor reputación CDN que salidas VPN/Tor (menos 429 y login walls), pero el circuito Tor rota y agrega latencia; una VPN agrega ToS y otro proveedor. El proxy corre el límite SSRF: hay que volver a probar el bloqueo a red privada con proxy set, y se pierde visibilidad directa de IP de origen. RSSHub/rss-bridge siguen siendo generadores de feeds detrás de Miniflux con egress aislado (§4/§7), no una capa que reemplace al lector.

**Abierto.** Los cinco puntos de §9 siguen siendo la frontera de evidencia: env de cookie por feed, path exacto del GET en Go, SSRF con proxy, vehículo del sidecar sin probar y ausencia de prueba live.

## 14. Upstream issue y vehículo proxy del fetch

Cierre de S10/S11 sobre §13: no se abre issue nuevo y se decide el vehículo del sidecar contra el inventario real del repo (todo file/cached; sin cluster, sin secretos y sin prueba live).

### 14.1. Veredicto del issue upstream: no abrir uno nuevo

**No hay issue nuevo: es duplicado/ruido.** La coincidencia exacta ya existe y el transporte HTTP que necesitamos ya está soportado; abrir otro issue no aportaría evidencia nueva.

- [Miniflux #2007 «Socks5 proxy»](https://github.com/miniflux/v2/issues/2007): abierta 2023-08-08, sigue abierta, último comentario observado 2026-03-25. Match exacto: **todas** las requests de Miniflux por un `socks5://user:pass@host:1080` autenticado. El mantenedor escribió el 2023-08-09: “Socks proxy and authentication are not implemented”; el comentario de 2026 pide SOCKS nativo **y** proxy por feed. Por eso no hay lane step para crear un issue.
- #4364 (2026-05-27) es un bug más estrecho de UI/validador para URLs SOCKS, cerrado 2026-05-28 como duplicado. Duplicados cerrados anteriores: #543, #1185, #1229, #343.
- El path HTTP del sidecar ya es soportado: `HTTP_CLIENT_PROXY` es el «Fetch via proxy» por feed, `HTTP_CLIENT_PROXIES` rota proxies separados por coma, y `HTTP_PROXY`/`HTTPS_PROXY` globales siguen el comportamiento de proxy del entorno de Go (§13).
- El obstáculo de sidecar en loopback ya está corregido: #4456 → [PR #4513](https://github.com/miniflux/v2/pull/4513), mergeado 2026-10-03 y shippado en [2.3.4](https://github.com/miniflux/v2/releases/tag/2.3.4) (“Restored support for proxies configured through HTTP_PROXY/HTTPS_PROXY, including across redirects”). La objeción vieja a `HTTP_PROXY=http://127.0.0.1:8888` ya no sostiene el diseño.
- WebSub es aparte (issue #639, abierto) y la integración con RSS-Bridge está fuera de alcance (#1759): ninguno cambia el veredicto de proxy.
- **Si alguna vez se autoriza contacto upstream**: comentar en #2007 usando la skill `.agents/skills/gh-issues`, con flujo draft → confirmación humana → publish. **No abrir un issue nuevo**; no se agrega un step de lane para crearlo.

### 14.2. Inventario de proxies y vehículo del sidecar

Estados: `DEPLOYED` (manifest y, cuando se indica, prueba), `PARKED`, `DANGLING`, `ANALYSIS` y `PLATFORM`. La columna de rol distingue forward proxy de reverse proxy; un `DEPLOYED` acá **no** implica anonimato.

| Artefacto | Estado | Rol real y evidencia |
| --- | --- | --- |
| gost en media (`gost:2.12.0`) | DEPLOYED | `apps/media/gost/base/helm-release.yaml:31-56,57-70`, `apps/media/gost/base/networking/cnp.yaml:6-38`: HTTP CONNECT `:8888` + SOCKS5 `:1080`, egress de metadata del arr-stack. Probado (CONNECT 200, túnel SOCKS5 y denegación cross-CNP: `odd/tasks/arr-forward-proxy.md:61-65`). Sale por la **misma IP residencial**, sin ganancia de anonimato (`docs/research/youtube-egress-privacy.md:11-14`). Sin secreto de auth desplegado; nano `50m/64Mi` request y `100m/128Mi` limit; non-root, RORFS, `drop ALL`. CNP media→`:8888`/`:1080`, gost→world `80/443`, sin `toFQDNs`. |
| gluetun + qBittorrent | PARKED | `apps/media/qbittorrent/base/helm-release.yaml:43,105-128,151-165,194`, `apps/media/qbittorrent/base/networking/cnp.yaml:76-120`, `apps/media/base/namespace.yaml:36-52`: WireGuard L3 con firewall/kill-switch. `replicas: 0`, sin proveedor; AirVPN elegida pero **no comprada** (`docs/guides/airvpn-activation-runbook.md:37,111-121`; sysadmin `docs/research/vpn-torrent-strategy.md:34,79`). Sólo nombres ESO: `k8s/qbittorrent/gluetun` con `WIREGUARD_PRIVATE_KEY`, `WIREGUARD_PRESHARED_KEY`, `WIREGUARD_ADDRESSES`, `VPN_PORT`; auth de qBit `qbittorrent-auth`. `NET_ADMIN`, root y rootfs escribible → excepción PSS de media; CNP world `:443`, UDP `51820`/`1637`. Kill-switch **no probado en vivo**. |
| slskd | PARKED | `apps/media/slskd/base/helm-release.yaml:111-120`, `docs/guides/arr-stack-standards.md:24`: mismo molde de gluetun, `SLSKD_NO_CONNECT=true`; estacionado hasta la VPN paga. |
| HAProxy en `vps-edge` | PARKED | `hosts/vps-edge/haproxy.cfg.template:1-45`, `haproxy-edge.service:14-18`, `odd/tasks/haproxy-vps-edge.md:3-5,24-27`, `docs/guides/post-vps-headscale-operations.md:3`: edge **inbound** `mode tcp` byte-preserving hacia headscale `:8443`; sin parse HTTP, sin terminación TLS, sin logs. Template + systemd + prueba local GREEN; cutover live BLOCKED por la compra del VPS (T4 sin check). **No es un forward proxy.** |
| `PROXY_URL` de Forgejo | DANGLING | `apps/forgejo/base/helm-release.yaml:442`, `apps/forgejo/README.md:5-6`, `docs/research/socks5-forward-proxy-reference.md:44-55`: string `socks5://egress-proxy.privacy.svc.cluster.local:9050` sin namespace/Service/manifests `privacy` → NXDOMAIN. El README sobredice ese valor; los espejos SSH lo bypassean. |
| Envoy/Cilium L7 + proxy-return | PLATFORM | `docs/adr/122-l7-dns-egress-standard.md:54-62,97-101`, `docs/adr/110-host-level-datapath-state-outside-gitops.md:20-22`: datapath de plataforma; `toFQDNs` por sí solo no es admisible; gost queda como workaround aceptado. |
| nginx (issuer de Authelia / tiles) | DEPLOYED | `apps/authelia/base/networking/in-cluster-issuer/deployment.yaml:1,53-60`, `apps/tiles/base/helm-release.yaml:28`: bridge TLS reverso y servidor de archivos estáticos; **sin rol de forward proxy**. |
| tinyproxy / privoxy / squid | ANALYSIS | `docs/research/SOCKS-ROI-analysis.md:45-50`, `docs/research/youtube-egress-privacy.md:11,43`, `docs/guides/haproxy-vps-edge.md:71-72`: tinyproxy soporta CONNECT y upstream socks5 ([sitio](http://tinyproxy.github.io/)) pero agrega una segunda superficie de proxy y quedó superseded por gost; privoxy figura explícitamente como «otra lane»; no hay deployment dedicado de ninguno de los tres. |
| Tor | ANALYSIS | sysadmin `inventory.md:80`, `notes/2026-11-09-cryptocurrencies-infrastructure.md:28,43`, `docs/guides/arch-systemd-deployments.md:10,42`, `docs/guides/egress-ip-privacy.md:31-32,82-86`: Tor Browser sólo en la workstation; binario/config del daemon stageados para Monero; intención de egress SOCKS5 compartmentado por identidad; `ssh -D` en VPS recomendado, no implementado. **Sin daemon ni proxy Tor desplegado en cluster.** «Tor como HTTP proxy» es correcto sólo en el límite de Miniflux: Tor expone SOCKS5 y necesita un frente HTTP CONNECT; Tor Browser no es un servicio. Auth de `SocksPort` y mapeo de circuitos nunca se commitean; los gates de threat-model exigen prueba E1 de leak/kill-switch (`skills/anonymity-audit/references/network-path-gate.md:19-25`). |

**Decisión del sidecar (default para el futuro `feat/miniflux`).** Tor daemon + frente gost HTTP CONNECT, con `HTTP_PROXY=http://<sidecar>:8888`, reutilizando el molde probado de `apps/media/gost` con cadena SOCKS5 hacia Tor. gost v2 admite proxy chains con upstream SOCKS5 (ejemplo upstream `-L=:8080 -F=socks5://server:1080`, [README v2.12.0](https://github.com/ginuerzh/gost/blob/v2.12.0/README.md); el listener del sidecar se alinea con `:8888`), listener/user-pass auth disponible, recursos Nano y CNP/probes probados. Incógnita principal: **DNS remoto y comportamiento fail-closed de la cadena**.

**Fallback.** Si gost no puede probar aislamiento de DNS remoto: Tor + Privoxy (`forward-socks5t / 127.0.0.1:9050 .`, [FAQ](https://www.privoxy.org/faq/misc.html#TOR)). Controles de leak Tor: `TestSocks 1` y `SafeSocks 1` ([check-for-leaks](https://support.torproject.org/little-t-tor/troubleshooting/check-for-leaks/)). Fail-closed sólo si no quedan reglas forward de fallback; son dos procesos y hay cero madurez en el repo.

**Escalada.** Cuando la reputación de salida o el fail-closed pesen más: gluetun + VPN paga; es el fail-closed más fuerte (firewall nunca se desactiva, HTTP proxy integrado `:8888`), pero exige compra, secretos VPN, `NET_ADMIN`/excepción PSS y `500m/256Mi`, con proof de túnel caído aún pendiente.

**Rechazos.** tinyproxy-only (no cambia la IP por sí solo, sin deployment en el repo y superseded por gost) y HAProxy (la instancia del repo es inbound de backend fijo en `mode tcp`, sin upstream SOCKS5 ni kill-switch).

**Checklist de prueba live (antes de llamar «resuelto» el transporte):**

1. Miniflux >= 2.3.4 con `HTTP_PROXY` al sidecar loopback/cluster y `FETCHER_ALLOW_PRIVATE_NETWORKS=0`.
2. IP externa directa vs proxy: difiere y coincide con la salida Tor/VPN elegida.
3. `TestSocks 1` sin leak DNS (o prueba de paquetes equivalente para gost).
4. Proxy/Tor caído = el fetch falla cerrado, sin fallback directo.
5. El bloqueo SSRF/red privada sigue activo con el proxy configurado.
6. `cilium-dbg preflight validate-cnp` + prueba de egress en k3d, respetando ADR-122 (`toFQDNs` no es un peer).
7. Aceptación del sitio de feeds y check de 429 desde la salida elegida.
8. Nombres y rotación de secretos; sin FQDN destino ni credenciales filtradas en logs.

## 15. Estado de implementación (`feat/miniflux`, 2026-11-21)

**Implementado en manifiestos:** namespace `miniflux`, HelmRelease app-template para `miniflux/v2:2.3.5` y para `gost:2.12.0`, CNPG `miniflux-db` en `longhorn-postgres`, dos CNP (app y proxy), HTTPRoute `miniflux.athanor.local` con Authelia ext-authz, `VMServiceScrape`, ReferenceGrant y adopción en `apps/kustomization.yaml`. Commits: `d9114ba2` (workload) y `5aaae8f0` (allowlist de scrape).

**Corrección 2026-11-24 (ADR-145):** este párrafo registra el estado de
2026-11-21, no el binding actual. El manifiesto converge `miniflux-db` a
`longhorn-strict-local` con `velero.io/exclude-from-backup: "true"`
(commit `c2e0c65d`). Actualización 2026-11-24: el cutover ya se ejecutó con
backup Barman verificado y restore idéntico (44/3607/2); las PVCs canónicas
están en `longhorn-strict-local`. Ver `odd/tasks/storage-class-convergence.md`.

**No reclamo:** anonimato Tor (no hay pin de imagen ni prueba de fuga), digest de Miniflux (Docker Hub 401 / GHCR 404), OIDC nativo de la app (la protección es ext-authz en el borde), ni validez live de `/metrics` y SSRF con `HTTP_PROXY`. Barman/S3 sí tiene payload `k8s/miniflux` y backup con restore probado; ver el tracker de convergencia.

**Gates locales observados:** kustomize 2/2, kubeconform 16/16, values-subset 30/0, namespace y label-taxonomy PASS, scrape-labels PASS después de registrar el binding chart-owned como UNKNOWN con expiry 2027-03-31, diff check limpio. `mise run testing:contract` dio **INCOMPLETE** (P1/P2 PASS, P3-P7 SKIP sin cluster), nunca PASS.

**Resultado k3d (2026-11-22):** con el socket rootful de `podman-rootful-k3d` el loop creó el cluster, `cilium status --wait` pasó y `cilium-dbg preflight validate-cnp` dio `All CCNPs and CNPs valid!`, incluidos `miniflux/miniflux-cnp` y `miniflux/miniflux-gost-cnp`. El `exit 1` del loop provino sólo de `cilium connectivity test`: 27 fallos `curl` exit 28 (DNS/egress de k3d), no los 2 signatures viejos y no un veredicto de política. El harness los trata ahora como SIGNAL (PR #795) y `down` borró el cluster limpio. SOPS no aplica: este workload usa ESO, no SOPS.
