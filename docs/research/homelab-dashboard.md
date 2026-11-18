# Homelab dashboard — Homepage ahora, arr-dashboard diferido

Date: 2026-11-16. Branch: `feat/homelab-dashboard`. Stack: Navidrome + Jellyfin (por venir) + torrent pipeline *arr (Radarr/Lidarr/Prowlarr/qui/qBittorrent).
Verdict: **Homepage Fase 1. arr-dashboard DEFER con trigger. SparkBox descartado.**

## 1. Decisión

| Pieza | Veredicto | Por qué (una línea) |
|---|---|---|
| Homepage `gethomepage/homepage` v2.3.0 | **DEPLOY Fase 1** | 33.7k★, 80MB imagen, ~50-150MB RAM, config 100% ConfigMap YAML, widgets k8s+longhorn+*arr, sin PVC ni docker.sock |
| arr-dashboard `Kha-kis/arr-dashboard` v2.24.1 | **DEFER Fase 2 con trigger** | OIDC+passkeys+AES-256, control real (Queue Cleaner, cleanup con approval, TRaSH rollback), pero 5x costo y abstrae lo que un principiante *arr tiene que aprender en UIs nativas |
| arrvantage `Kazwahs/arrvantage` v1.6.1 | Descartado por ahora | 6★, sin OIDC, API keys en texto plano, read-mostly |
| SparkBox / TomSparkBox | **Descartado** | Appliance `curl | bash` con panel propio, no es HelmRelease declarativo; incompatible Flux+SOPS+CNP |
| Heimdall / Flame / Dashy / Homarr / stashboard / lab-dash | No panel operativo | Launcher o DB-en-PVC o sin widgets *arr o con docker.sock — ver §4 |

## 2. Plan en fases

**Fase 1 — Homepage (ahora):**
- `apps/media/homepage/` o `apps/dashboard/homepage/` con app-template, `services.yaml` en ConfigMap, `HOMEPAGE_VAR_*` desde ExternalSecret (nunca API keys en YAML).
- Sin `docker.sock`. Réplica 1, `strategy: Recreate`. Forward-auth Authelia delante.
- Sizing inicial: requests `50m/128Mi`, limits `500m/512Mi`, sin PVC. ~0.6% CPU / 0.4% RAM de lo disponible (8000m/28Gi).
- Widgets día 1: radarr, lidarr, prowlarr, qui, qbittorrent, navidrome + placeholders sonarr/jellyfin + `kubernetes.yaml` + `longhorn`.

**Fase 2 — arr-dashboard (solo si se cumple el trigger):**
- Trigger (cualquiera): 2da instancia *arr, o cola trabada >1/semana durante 1 mes, o backlog limpieza/duplicados, o pedir UI a otro humano sin kubectl.
- Sizing: requests `250m/512Mi`, limits `1500m/1536Mi`, PVC Longhorn `1Gi` (`/config/prod.db`), réplica 1 + `Recreate`, OIDC contra Authelia (`/auth/oidc/callback`), SQLite primero (Postgres solo si la DB pasa 1GB o hay corrupción).
- Requiere `qui` ya desplegado para ver torrents (arr-dashboard no habla qBit directo, federa vía qui).

**No hacer:** Postgres dedicado en Fase 1, doble panel desde el día 0, exponer dashboards sin Authelia delante.

## 3. Recursos (de `docs/conventions/hardware-limits.md` + `kubectl top` 2026-11-16)

Nodo 12 hilos/32GB → workloads ≤8000m/28Gi, caps 7000m/24Gi en requests. Hoy: uso real 3948m/15220Mi, requests en papel 8310m (ya sobre el cap) → todo lo nuevo entra con requests flacos.

| Workload | Requests | Limits | Storage | Nota |
|---|---|---|---|---|
| Homepage | 50m/128Mi | 500m/512Mi | 0 (ConfigMap) | Imagen 80MB comprimida |
| arr-dashboard SQLite | 250m/512Mi | 1500m/1536Mi | 1Gi PVC | 2x Node `--max-old-space-size=768`; issue #427 OOM es la prueba del techo |
| arr-dashboard Postgres | +200m/256Mi (pg) | +1000m/1Gi (pg) | +5Gi (pg) | Solo Fase 2 tardía |
| Ambos Fase 1+2 | 300m/640Mi | 2000m/~2Gi | 1Gi | 3.7% CPU / 2.2% RAM en requests |

Media actual para escala: radarr 1m/133Mi, lidarr 2m/132Mi, navidrome 1m/23Mi, qui 4m/36Mi. Homepage pesa como 2-3 de ellos; arr-dashboard pesa como 5-10x Homepage.

## 4. Por qué no los otros (una línea cada uno)

- Homarr: OIDC+grupos lindo, pero dashboard vive en DB en PVC (deriva GitOps) + pide 500MB RAM.
- Dashy: YAML sin DB y OIDC/header-auth ideal, pero cero widgets *arr nativos.
- Heimdall 9.4k★: `Enhanced apps` sí tocan APIs sin socket, pero config en SQLite/UI + mapear `X-Remote-User`→`REMOTE_USER`; solo launcher.
- Flame 6.6k★: solo links+search, 1 password, 3 años abandonado entre releases.
- `VahaC/stashboard` 1★: control-plane Docker/Proxmox, no dashboard k3s. `twilio/stashboard`: archivado 2015.
- `AnthonyGress/lab-dash` 733★: toca APIs y el socket es removible (#184), pero doble login + GPL-3.0 + 2.0 pendiente; alternativa, no titular.
- `med10/homedash` = `dirazi83/HomeDash`: 0★, muerto desde marzo, 5 servicios + `docker.sock` en watchtower + terminal web; kill duro.

## 5. Responder al operador nuevo en *arr

El visual que necesitás el día 0 ya lo tenés: UIs nativas de Sonarr/Radarr/Prowlarr/qui. Muestran cola, `stalled/rejected/import failed` con motivo. arr-dashboard agrega (limpieza, tagging, TRaSH, hunting) cuando ya entendés el loop `indexer → *arr → qBit → carpeta → Jellyfin/Navidrome`. Empezar por el meta-dashboard esconde la causa. CLI + harness para el día 30, no para el día 0.

## Fuentes

- `gethomepage/homepage` tags (80MB amd64), `gethomepage.dev/installation/{,k8s/,docker/}`, widgets `services/` + `info/` (kubernetes, longhorn, sonarr/radarr/lidarr/prowlarr/bazarr/seerr/navidrome/qbit).
- `Kha-kis/arr-dashboard` README + `docker-compose.yml` (`--max-old-space-size=768` x2, 1 API por DB, #829), wiki Authentication-Guide (OIDC), `arr-dashboard:docs/QUI.md` (federación qui), issue #427 OOM, releases v2.17.0–v2.24.1.
- `Kazwahs/arrvantage` README/SETUP/`app.py` (sin OIDC, `config.json` plano). `tomsparkbox.com` + `loponai/arrstack` (appliance, no chart).
- Local: `docs/conventions/hardware-limits.md`, `kubectl top node` + `top pods -n media` 2026-11-16.
