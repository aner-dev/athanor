# Valkey Deployment ROI Analysis (Nucifraga / fetch-stack)

Status: research — no deployment authorized. Branch: `docs/valkey-roi-analysis`.
Question: ¿deployear Valkey como DB cache engine del homelab tiene ROI positivo hoy?
Second question: ¿existe una alternativa Rust a SearXNG que justifique un switch?

## TL;DR

- **Valkey en cluster hoy: ROI negativo.** Cuesta ceremonia `apps/` (CNP + PVC + pin + automation) por un beneficio que el fetch-stack aún no puede consumir: el TTL por host no existe en código, el observation window T4 sigue BLOCKED, y el consumidor más fuerte de un Valkey compartido no es Nucifraga sino Forgejo (que ya tiene el adapter escrito y esperando).
- **Valkey en workstation-podman como sibling del fetch-stack: ROI neutro-positivo, barato de probar.** Idle ~3-5 MB, imagen alpine 18 MB, cabe sin tocar el budget del nodo. Es el camino si se quiere TTL por host + contadores 429 + memo de rerank sin pagar ceremonia de cluster.
- **SearXNG se queda.** No existe drop-in Rust hoy: Websurfx sigue fuera por API intencionalmente divergente + x86_64-only (su "Redis-mandatory" sí quedó obsoleto — corrección al registro), SlopSearX es Rust + API-compatible pero exige Valkey + Brave key con 14★ y un maintainer. Primary + fallback on-demand sigue siendo la arquitectura correcta.
- **Ubicación:** Valkey no va a `src/` (ADR-074: `src/` es app code, Flux nunca lo referencia). Va a `apps/<ns>/` si es compartido por ≥2 workloads de cluster, o a workstation-podman si sus consumidores son herramientas del operador.

## 1. Estado actual: Valkey no existe acá

| path:línea | contenido |
|---|---|
| `odd/tasks/fetch-resilience.md:27` | SlopSearX watch-listed con "Valkey + key-gated verticals" |
| `odd/tasks/fetch-resilience.md:28` | Degoog gana vs "Python+Valkey" — Valkey contado como sobrecosto |
| `odd/tasks/fetch-resilience.md:29` | Websurfx rechazado ("Redis-mandatory" — ver §3, hoy obsoleto) |
| `docs/til/2026-11-05-no-searxng-in-k8s.md:17` | "PVC para Valkey" como costo cierto de un `apps/searxng` |
| `containers/fetch-stack/searxng.settings.yml:9` | `limiter: false` — limiter in-process, no Valkey |
| `apps/forgejo/base/reference/future-improvements.md:1,6,13-14` | Valkey previsto como cache de Forgejo (`FORGEJO__cache__ADAPTER: redis`, `<valkey>.database.svc:6379`) |

El lane `Cache (Redis) TCP 6379` ya existe como clase de tráfico Cilium, así que la red no es el problema: el problema es la ceremonia.

## 2. Baseline real: lo que el file-cache ya hace (y lo que no)

`scripts/fetch.sh`: L0 = KV de archivos con key sha256 (`:30-52`), **un TTL plano `TTL=86400` para search y scrape** (`:15`), keys `search:$query` / `scrape:$url`. Observabilidad = JSONL `calls.log` (`:19-27`). `probe.sh` = 3 queries × 7 engines a JSONL, sin agregación.

Gap documentado≠implementado: la doctrina `fetch-strategy` promete "TTL per host (docs 24h / news 1h)" pero el código tiene un solo TTL. Valkey `EXPIRE` por key cerraría ese gap sin tocar el contrato del script.

Tres ganancias concretas si existiera (con consumidor nombrado):

1. **TTL por host + colas** — consumidor: `scripts/fetch.sh` L0.
2. **Contadores 429 / circuit breaker** — hoy un fallo es solo `exit:1` en JSONL; el quota-guard (S6) no tiene estado compartido. `INCR`+`EXPIRE` por host/proveedor da el "remaining budget" que el skill exige. Consumidores: `fetch.sh` + quota-guard + `probe.sh`.
3. **Memo de rerank / curvas de presencia** — memoizar `(engine,query_hash)` normalizado y agregar presencia/latencia en sorted sets en vez de `jq -s group_by` sobre un log creciente. Consumidores: `probe.sh`/T4 y el rerank futuro de Nucifraga.

## 3. Costo Valkey (evidencia web, no intuición)

- Idle real 3.4 MiB (`memory.current`, maxmemory 256mb); instancia vacía ~3 MB; 1M keys chicas ~85 MB; 1M hashes ~160 MB. Idle 5 MB, instalación 49 MB disco.
- Imagen `valkey:9.1.3-alpine` 18 MB registry (amd64+arm64); `minimal-valkey` 14 MB comprimido. Ojo: `8.1-alpine` saltó a 278 MB vs 39 MB en 8.0 (regresión reportada, pin por digest como siempre).
- Por qué existe Valkey: fork community de Redis tras el cambio de licencia Redis a RSALv2/SSPL (2024). Protocolo compatible — clientes `redis` hablan con Valkey sin cambios (no verificado por prueba en este repo contra Websurfx).
- Budget del nodo (`docs/conventions/hardware-limits.md:34-40,52-58`): 28 GB / 8000m útiles; tamaño Pequeño = 256Mi req / 512Mi limit. Un Valkey <1 GB dataset cabe en Pequeño con requests 64-128Mi. **La RAM no es el constraint; la ceremonia `apps/` sí** (CNP + PVC + pin + automation + gates L1-L4), igual que el TIL que frenó `apps/searxng`.

## 4. Alternativas Rust a SearXNG (re-verificado 2026)

**Websurfx** (`neon-mmd/websurfx`, Rust, AGPL-3.0, 11 engines reales: bing, brave, duckduckgo, librex, mojeek, qwant, searx, sepiasearch, startpage, wikipedia, yahoo):

- "non-SearXNG JSON" — SIGUE VIGENTE. Issue #797 (drop-in replacement) OPEN/REOPENED desde 2026-05-09, sin PR; divergencia intencional (`json=true` vs `format=json`, `description` vs `content`, `relevanceScore` vs `score`).
- "x86_64-only" — SIGUE VIGENTE (README System Requirements).
- "Redis-mandatory" — OBSOLETO. `Cargo.toml` tiene `default = ["memory-cache"]` (moka), `redis-cache` opcional; imágenes `memory|nocache|redis|hybrid`. **Corrección al registro:** `odd/tasks/fetch-resilience.md:29` y `docs/research/agentic-fetch-resilience.md` citan un motivo que ya no existe. Re-evaluar por API + arquitectura, no por Redis.

**Otros:**

| Proyecto | Lenguaje | Licencia | API SearXNG-compat | Engines | Estado |
|---|---|---|---|---|---|
| SlopSearX | Rust (core) + MCP Python | MIT | Sí (`format=json`) | 51 | 14★, v0.4.0 2026-09; exige Valkey + Brave key |
| Whoogle | Python/Flask | MIT | No (solo Google) | 1 | MUERTO (jul-2026, sin resultados) |
| 4get | PHP | AGPL-3.0 | No (shape propio) | varios | Activo nov-2026 |
| LibreX | PHP | AGPL-3.0 | No | pocos | Mantenimiento bajo |
| Degoog | TypeScript/Bun | n/v | No (API propia + MCP) | n/p | Activo, fallback documentado |

Rewrites Rust de un autor (metasearch-rust, searxng-rs): infant, no auditables como reemplazo.

## 5. Veredicto

1. **Valkey hoy: no deployear en cluster; workstation-podman como experimento barato si se quiere.** El trigger real no es "Valkey es barato" (lo es: ~5 MB) sino "¿hay un consumidor que pague la ceremonia?". Hoy no: el fetch-stack corre con file-cache y el observation window sigue BLOCKED. El primer consumidor real sería el TTL-por-host + contadores 429 de Nucifraga Track A, y el segundo es Forgejo (adapter ya escrito). Cuando Track A mida 429s reales que el JSONL no puede agregar, Valkey deja de ser hipótesis.
2. **SearXNG primary + fallback on-demand intacto (D1).** El riesgo de L3 es IP-reputation/bloqueo y se compra con años de engines, no con lenguaje. Ruta de escape ya pagada: `format=json` estable. Si algún día se evalúa SlopSearX, notar que trae su propio Valkey obligatorio — decidir Valkey-standalone antes evita pagar dos.
3. **Nombre:** Nucifraga LOCKED como marca FOSS (decisión usuario 2026-11-14). Paths funcionales no se renombran.

## 6. Open questions (no bloquean este doc)

- (a) ¿SearXNG acepta Valkey como backend de limiter/cache? Solo observado `limiter: false`; no verificado.
- (b) Compatibilidad protocolo Valkey ↔ crate `redis` de Websurfx: no probada.
- (c) Licencia exacta de Degoog: no extraída.
- (d) Registries de nombre (crates.io/PyPI/npm/DNS) para Nucifraga: GitHub name-search libre, resto pendiente.

## Sources

- Repo: `odd/tasks/fetch-resilience.md:27-29`, `docs/research/agentic-fetch-resilience.md:87`, `docs/til/2026-11-05-no-searxng-in-k8s.md:17`, `scripts/fetch.sh:15,19-27,30-52`, `containers/fetch-stack/searxng.settings.yml:9`, `apps/forgejo/base/reference/future-improvements.md:1,6,13-14`, `docs/conventions/hardware-limits.md:34-40,52-58`, `docs/adr/074-monorepo-src-lane.md`.
- Web: `https://github.com/neon-mmd/websurfx/issues/797`, `https://github.com/magnus919/SlopSearX`, `https://github.com/benbusby/whoogle-search`, `https://valkey.io/topics/faq/`, `https://github.com/valkey-io/valkey/issues/2040`.
