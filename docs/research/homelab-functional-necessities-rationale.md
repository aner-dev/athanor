# Homelab functional necessities — rationale SSOT (lifespan oriented)

Fecha: 2026-11-21. Estado: VIVO — marco de rationale, no inventario de workloads.
Origen: prompt del operador (2026-11-21), verificado contra ADRs, convenciones y el research de selección RSS.

**Este documento responde al porqué, no al qué.** Si querés saber *qué* corre, mirá `apps/`, `clusters/` y `infrastructure/`; si querés saber *por qué existe*, empezás acá. El activo es la necesidad + la decisión, no la lista de HelmReleases.

## 1. Respuesta a la pregunta conceptual

**Sí, el homelab como potenciador de carrera es correcto**, pero el valor no es “tener Kubernetes”: es operar sistemas con contratos, observabilidad, seguridad, recuperación y decisiones documentadas. Kubernetes profundo se aprende cuando un incidente te obliga a entender RED vs discovery, egress, storage y reconciliación — no acumulando manifiestos.

**Sí a RSS, con una corrección**: RSS/Atom no es una capa de software que optimiza noticias; es un formato/protocolo pull descentralizado. La capa software es el agregador (ver [rss-reader-selection](rss-reader-selection.md)). RSS da desacople, portabilidad vía OPML, privacidad y archivo propio; no da descubrimiento, deduplicación, resumen ni verificación — eso va encima con filtros, full-text y una capa AI opcional.

**Sí a este markdown file como SSOT**, con una condición: documenta necesidades y razones, nunca duplica el estado de los deployments. Un inventario paralelo se pudre; un rationale bien enlazado envejece bien.

## 2. Principios lifespan

| Principio | Cómo se respeta acá |
| --- | --- |
| Portabilidad del activo | OPML + archivo de artículos antes que cualquier lector; el lector es reemplazable. |
| Propiedad de la información | Fetch en servidor propio; sin perfilado third-party; backups bajo las 4 buckets de ADR-047. |
| Decisiones verificables | Cada necesidad apunta a un ADR, research o archivo con `path:line`; nada se apoya en memoria. |
| Recuperabilidad | Todo dato canónico tiene carril de backup declarado antes de existir (ADR-023/047/052). |
| Claridad de límites | Red internal-only, secretos nominales (nunca valores), observabilidad como contrato. |
| Resumabilidad | ODD + worktrees: una idea, una rama, un documento vivo. |

## 3. Mapa de necesidades → respuesta en el homelab

Cobertura inicial: gaps transversales. Las filas por workload específico se agregan cuando cada worktree cierra; el SSOT crece por decisión, no por inventariado automático.

| ID | Necesidad funcional / gap | Por qué importa (carrera + vida) | Respuesta en el homelab | Evidencia | Estado |
| --- | --- | --- | --- | --- | --- |
| N1 | Aprender Kubernetes en profundidad y poder demostrarlo | Diferencia entre “uso K8s” y “operó un cluster con contratos”; el mercado paga lo segundo | Declaración total: Flux, Kustomize, ADRs, pruebas L1-L6 y postmortems | `AGENTS.md` (Purpose); `docs/guides/testing-and-validation.md` | Anchored |
| N2 | Backbone de interacción con internet asistida por AI | El informarse es infraestructura personal, no hábito dependiente de plataformas | Capa RSS self-host (Miniflux decidido) + stack fetch local (CRW/SearXNG) + feeds propios | [rss-reader-selection](rss-reader-selection.md) §§11-13, §15; `docs/research/agentic-fetch-resilience.md`; `src/personal-site/config.toml:10,24` | Manifiestos adoptados en `feat/miniflux`; PR/push bloqueados por Forgejo SSH |
| N3 | Portabilidad y propiedad de la información | Un SaaS puede cambiar el algoritmo o cerrar; el OPML y el archivo son tuyos | OPML como activo, full-text en Postgres, backup canónico | [rss-reader-selection](rss-reader-selection.md) §2; ADR-047/052 | Principio |
| N4 | Filtrado, performance, privacidad y seguridad del flujo de noticias | Pedido explícito; optimizar las cuatro variables sin delegarlas | Reglas + scraper + full-text, fetch propio, egress CNP y Authelia en el borde; OIDC nativo diferido | [rss-reader-selection](rss-reader-selection.md) §§5-7, §§11-13, §15; ADR-119; ADR-037 | Manifiestos implementados; prueba live pendiente |
| N5 | Gobernanza de decisiones y anti-rot | Sin rationale, el cluster se vuelve arqueología; cada cambio necesita un porqué | ADRs + research index + este SSOT | `docs/adr/INDEX.md:5`; `docs/research/INDEX.md:3-5` | Anchored |
| N6 | Secretos sin exposición ni deriva | Un token filtrado cuesta más que cualquier uptime | SOPS/Teller para bootstrap, OpenBao + ESO para apps, valores nunca en transcript | ADR-032; ADR-088; `docs/guides/homelab-secret-management.md` | Anchored |
| N7 | Observabilidad y detección temprana | No podés aprender de un incidente que no mediste | VictoriaMetrics/Logs/Traces + ntfy por app; scrape como contrato | `docs/guides/new-workload-observability-standard.md`; `alerts-manager-ntfy.yaml:56` | Anchored |
| N8 | Zero-trust de red y exposición controlada | La superficie pública es un pasivo permanente | Cilium CCNP/CNP con selectores namespace-prefijados, Tailnet-only, Authelia | ADR-040/061; `docs/conventions/website-exposure.md:16-17`; ADR-119 | Anchored |
| N9 | Datos canónicos recuperables | “Para toda la vida” exige probar restore, no solo backup | CNPG + `longhorn-postgres`, Barman/RustFS, 4 buckets | ADR-023/047/052 | Anchored |
| N10 | Presencia profesional y contenido reutilizable | Carrera = evidencia pública de criterio técnico | Sitio personal EN+ES con RSS desde el día uno + TILs | `src/personal-site/`; `odd/tasks/personal-site.md:69`; `docs/til/README.md:9-10` | Anchored |
| N11 | Entrega confiable y baja fricción de cambio | Un cambio no debería ser una apuesta | Commits firmados, base integrity, Renovate con policy, gates CI | ADR-087; ADR-015; `.forgejo/workflows/pr-gate.yaml` | Anchored |
| N12 | Aislamiento y resumabilidad del trabajo | Sesiones se cortan; el worktree tiene que contar la historia | Una rama = un worktree = un documento vivo ODD | `docs/conventions/worktree-workflow.md`; `docs/conventions/branch-worktree-naming.md` | Anchored |
| N13 | Conocimiento local y cultura de fuentes | Repetir el mismo error no es aprendizaje | TILs, ADRs, skills y research enlazados desde el índice | `docs/til/README.md`; `docs/research/INDEX.md` | Anchored |
| N14 | Anonimato y transporte de fetch de fuentes externas | La privacidad del flujo de información se degrada si el fetch queda atado a perfiles third-party; la decisión debe sobrevivir al lector | No cambia el modelo pull ni el archivo local: sidecar HTTP CONNECT con default Tor + gost (`HTTP_PROXY=http://<sidecar>:8888`), fallback Tor + Privoxy y escalada a gluetun + VPN paga; CNP FQDN y SSRF en off; SOCKS5 nativo queda descartado | [rss-reader-selection](rss-reader-selection.md) §§13-14 (veredicto upstream, inventario, decisión y checklist de prueba live); `apps/media/gost/base/helm-release.yaml:31-70`; `docs/research/youtube-egress-privacy.md:11-14` | gost HTTP CONNECT implementado (fail-closed, IP residencial); Tor/anonimato pendiente |

## 4. Decisiones derivadas

| Decisión | Documento | Verdicto |
| --- | --- | --- |
| Lector RSS / agregador de noticias | [rss-reader-selection](rss-reader-selection.md) | Miniflux titular; FreshRSS relevo si aparece la necesidad de queries/XPath + multiusuario; CommaFeed tercero |
| Capa de fetch para agentes | `docs/research/agentic-fetch-resilience.md` | CRW (L2) + SearXNG (L3), pagado default 0 |
| Presencia pública | `odd/tasks/personal-site.md` | Zola, EN+ES, RSS por idioma desde el inicio |
| Vehículo de chart para Miniflux | [rss-reader-selection](rss-reader-selection.md) §12 | bjw-s app-template con pin OCI compartido + digest; excepción registrada a ADR-113 por chart stale, Bitnami PostgreSQL embebido, ausencia de digest y propiedad de secretos/CNP fuera del chart |
| Transporte de fetch / anonimato | [rss-reader-selection](rss-reader-selection.md) §13 | HTTP CONNECT sidecar delante de `HTTP_PROXY`, nunca SOCKS5 nativo; pull por GET se mantiene; SSRF con proxy sin probar |
| Implementación Miniflux | [rss-reader-selection](rss-reader-selection.md) §15; `odd/tasks/miniflux.md` | Manifiestos y gates locales listos en `feat/miniflux`; k3d/push/PR bloqueados por Forgejo SSH `No route to host`; no se reclama anonimato ni backup S3 |
| Issue upstream y vehículo del sidecar | [rss-reader-selection](rss-reader-selection.md) §14 | No abrir issue nuevo: #2007 cubre SOCKS5 con auth y el loopback de `HTTP_PROXY` ya se corrigió en 2.3.4; si se autoriza contacto, comentar en #2007 con la skill `gh-issues` (draft → confirmación humana → publish). Default del sidecar: Tor + gost HTTP CONNECT, con fallback Privoxy y checklist de prueba live en §14 |

## 5. Cómo mantener este SSOT

- [ ] Al proponer un deployment nuevo: escribí primero el gap que resuelve y su evidencia; recién entonces el manifiesto.
- [ ] Si la decisión cambia: actualizá la fila y enlazá el research/ADR nuevo; no borres el razonamiento viejo sin reemplazo.
- [ ] Si aparece un ADR: agregalo en la columna Evidencia, nunca copies su contenido acá.
- [ ] Si una fila queda sin evidencia verificable: pasa a `Gap abierto`, no a “Anchored”.
- [ ] No pongas valores de secretos, estado de cluster ni números de recursos no medidos.

## 6. No-goals

- No es inventario de workloads (eso es `apps/` + `clusters/`).
- No es runbook operativo (eso es `docs/guides/`).
- No es ADR: solo apunta a ellos; se promueve a ADR si una decisión pasa a ser vinculante.
- No prueba reachability de red: eso requiere gate live (`/targets` UP + hubble sin drops).

## 7. Próximo paso

El worktree `feat/miniflux` ya aplicó la decisión de vehículo de §12 (app-template sobre el pin compartido) y PostgreSQL en CNPG; los commits y gates locales están en §15 del research. El estado actual no es “deploy listo”: Forgejo SSH responde `No route to host`, así que no se pudo pushear la rama, bootstrapear Flux en k3d ni abrir PR. Al restablecerse la red se reanudan T4 (disposable-full: CNP preflight, SSRF con proxy, `/metrics`, fail-closed) y T6 (push + PR). El sidecar implementado es gost HTTP CONNECT fail-closed, todavía **no anónimo**: la cadena Tor sigue pendiente de pin de imagen y prueba de fuga. No se abre issue upstream: se referencia #2007 si alguna vez se autoriza contacto.
