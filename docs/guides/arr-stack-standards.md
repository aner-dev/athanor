# Arr-stack standards (dense) — L0→L4 + Headscale

Status: Active (feat/arr-stack, base forgejo/main@ba00ca0c). Foundation: `odd/tasks/arr-stack-first-deployment.md` (DECIDED 2026-11-09: single PVC Retain, Tailnet+LAN, movies-first, VPN pending).
Scope: Todo el arr-stack, independiente de pelis/series/música. Shapes, no valores. Sin MATERIAL secreto.

## L0 invariantes (valen para todo manager)
- Un filesystem: single PVC `longhorn-media-retain` (replica 1, xfs, Retain, allowVolumeExpansion) con `subPath: incomplete/ + complete/ + media/`. Q2e (`docs/guides/storage-management.md:108-109`): partir PVCs degrada import a copia 2x y rompe seeding. TRaSH hardlinks: no hay hardlink entre filesystems distintos.
- Taxonomía: `/data/torrents/{complete,incomplete}` + `/data/media/{movies,tv,music}` (music reservado fase 2). Managers RW, consumers (Jellyfin/Navidrome) RO. `longhorn-media-xfs` = queues re-descargables; `media-retain` = library; sqlite de cada app en `longhorn-strict-local` aparte (`storage-classes.yaml:35-78`, 8 clases).
- Identidad: `UID:GID 568:568 + fsGroup 568 + umask 002` (dirs 775/files 664), per-app user + grupo compartido (bjw-s app-template 5.x + TRaSH).
- Lifecycle: `incomplete/` sin backup + limpieza qBit/cron, `complete/` snapshots only, `media/` Retain + snapshots. `longhorn-recurring-jobs.md:68-70` prohíbe selectores class-wide; jobs por grupo `<app>`, nunca `default`.
- Red: CNP molde ntfy (`apps/observability/ntfy/base/networking/cnp.yaml:4-41`), DNS heredado vía `ccnp-global-dns-egress` (nunca `:53` per-workload), labels en Kustomization (ADR-045), `base/` shape vs `production/` instancia (ADR-072).
- Secreto: `contract.yaml → bao:converge → ExternalSecret → bao:audit --live` (convention §11). SOPS nunca en `apps/` (ADR-032). Pin exacto (ADR-015). `app-stateful` para datos (precedente forgejo/atuin/linkding).
- Namespace: **una sola namespace `media` para toda la familia** (L0.5, DECIDED 2026-11-10). Habitantes: Prowlarr (`apps/media/base`, L2), el plano torrent completo gluetun+qBit (`apps/media/qbittorrent`, L1, migrado 2026-11-11 desde su namespace propia) y qui (`apps/media/qui`, WebUI humana de qBit, HTTPRoute interna). Ambos bases viven bajo `apps/media/` con una sola entrada layer-05 (`apps/media/production/kustomization.yaml`); son bases separadas porque cada una fija su propio `app.kubernetes.io/name` y de eso dependen los CNP. PSS de la namespace: **`enforce: privileged` + `warn: restricted`** (ADR-117, capability-class privileged) — PSS es namespace-wide y gluetun necesita `NET_ADMIN` + uid root + rootfs escribible; gluetun queda acotado (`drop ALL` + solo `NET_ADMIN`, sin `privileged`, sin hostPath/hostNetwork) y el guardrail es un gate CI pre-merge sobre `apps/media/`, nunca un policy engine runtime. Por qué: cada `apps/<app>/base/networking/cnp.yaml` se escribe una vez por familia, no por app. Consecuencia a tener presente: el sqlite de Prowlarr (`/config`) guarda las API keys de los indexers cargados por UI, así que si ese PVC entra en la lane S3 esas credenciales viajan al bucket `athanor-backups` — decidir al agregar el RecurringJob.
- Migración de namespace = cirugía humana, no reconciliación: una PVC es inmutable en namespace y el PV de `/data` es Retain, así que el cutover es `claimRef` sobre el PV + claim nueva en `media` (runbook en `odd/tasks/qbittorrent-post-vpn.md`). Y las labels `recurring-job-group.longhorn.io/<app>` NO se copian solas del PVC al Volume cuando se agregan después del provisionamiento (verificado en vivo 2026-11-11: volumen `qbittorrent-data` y `prowlarr` sin la label de grupo, cero snapshots): paso 2 de `longhorn-recurring-jobs.md` (label imperativa sobre el Volume CR) sigue siendo obligatorio. `athanor.io/metrics-scrape` también es estado de familia: el target blackbox de qBit depende de esa label en `media`.
- Observabilidad: media apps sin `/metrics` → declarar ausencia + README (precedente headplane). `PurgeMissing: never` mientras un manager mueva archivos.

## L1 plano torrent (feat/qbittorrent-server)
- gluetun firewall = kill-switch, nunca se desactiva (wiki `faq/firewall.md`). Sin VPN = sin internet por netns. Deployar sin pagar deja qBit bloqueante: sirve para probar storage/CNP/wiring sin filtrar IP.
- `FIREWALL_INPUT_PORTS` existe para sidecars k8s (sin eso Service/probes parecen app rota). `FIREWALL_OUTBOUND_SUBNETS` sin pisar rango del túnel (mata PF NAT-PMP `10.x.x.1:5351`, gluetun#3013).
- PF = POST loopback `127.0.0.1:8080/api/v2/app/setPreferences` (`listen_port + current_network_interface + random_port false + upnp false`, requiere `bypass_local_auth`; DOWN resetea `listen_port:0`). Solo anda compartiendo netns. `VPN_PORT_FORWARDING_LISTENING_PORTS` prohibido con torrent clients.
- Trampas k8s: regla IPv6 stale `table 51820` en restart brusco → `strategy: Recreate + postStart ip rule del`; gluetun como initContainer restartable solo en k8s ≥1.29 (versión del cluster PROVISIONAL).
- Handoff a *arr por `emptyDir` con `/tmp/gluetun/forwarded_port` (puerto real), no PV extra. `qbit_manage`/categorías: Exa rate-limit 429, sin evidencia primaria — queda como gap.
- Tor no es plano de torrent (no transporta UDP; torsocks lo bloquea) y usarlo para BitTorrent daña la red común: torrent va por VPN L3 (AirVPN/WireGuard en gluetun, port-forward en Client Area), Tor queda para TCP sensible por compartimento. Ver `docs/til/2026-11-16-tor-is-not-for-torrenting.md`.

## L2 indexers (feat/prowlarr)
- Prowlarr = SSOT de trackers (Sync Level `Add and Remove Only` vs `Full Sync`; URLs + API keys por app). Indexers se syncean por capabilities/categorías.
- Boundary: **Prowlarr NO syncea download clients** (wiki `prowlarr/settings#applications`). qBit se configura en cada Radarr/Sonarr/Lidarr. Esperar grab end-to-end de `feat/prowlarr` es error de slice.
- `Full Sync` hace a Prowlarr SSOT y choca con config-as-code posterior (Recyclarr/Guide-Sync). Decidir antes de click-ops.
- Criterio de selección: `docs/guides/torrent-provider-criteria.md` (firewall de 5 gates + scoring). Ningún provider se admite sin un `coverage-gap` con nombre, y los dominios salen solo de la `indexer-definition`.

## L3a pelis & series (feat/radarr, Sonarr fase 2)
- Hardlinks + atomic moves default, mismo FS obligatorio; Remote Path Mapping es "DUMB search/replace" y rara vez needed en containers — si lo necesitás, divergieron los mount roots (regresión decisión 2).
- Naming Jellyfin-flavoured (TRaSH): folder `[imdbid-tt…]/[tmdbid-…]` Radarr, `[tvdbid-…]` Sonarr (Jellyfin sin IMDb en shows); ID mejor en **file** que en folder (el folder se crea al agregar, a veces sin ID); filtrar reservados `< > : " / \\ | ? *`; Sonarr `Season {season:00}` nunca `S01`.
- Quality: Quality > CF > protocolo > indexer > seeds > tamaño. Proper/Repacks "Do Not Prefer" con score por CF. Perfil "HD Bluray + WEB" 6–15GB/1080p; Remux 20–40GB cambia cuántas entran en 810GB (ADR-012). Recyclarr/Guide-Sync como CronJob calza con GitOps.
- Skills MCP (`servarr-mcp`, `yarr` Rust fail-closed con elicitación) son superficie runtime post-deploy; el molde casa es wrapper `.agents/skills/`, no copia.

## L3b música (feat/lidarr + feat/navidrome)
- Lidarr: `downloads/` ≠ library root, mismo FS para hardlink. Trackea por **path absoluto** en `lidarr.db` (`TrackFile` table, sin hash/inode) — **solo Lidarr mueve/renombra**; `mv` masivo huérfana la DB (por eso Retain).
- Split canónico: `Write Tags: Never` si Beets es writer; `import.move/copy: no` obligatorio. Clásico necesita `work/mb_workid/movement` (plugins Classical Extras, Picard `Work & Movement`); sin `work` es indistinguible en Navidrome. Import duro: álbum ≥80%, peor track ≥60%, `recording_id` peso 10. Metadata en 3 cachés (MB → Servarr mirror → local).
- Navidrome: RO de tags, agrupa por tags no paths. Esenciales `Title/Artist/Album/Album Artist/TrackNumber`; `Various Artists + COMPILATION=1`, `ARTISTS` plural. Scanner: `ScanOnStartup true`, `Schedule 0` disabled, watcher sobre mismo PVC RO, `PurgeMissing: never` mientras Lidarr mueva, métricas opt-in.
- Pipeline burst: `qBit VPN → complete → Lidarr import → Picard/Beets SIN VPN → Navidrome`. Curation (MB/Picard/Beets lookups, matching, scans, retag) no quema VPN todo el año.

## L4 consumers + acceso
- Jellyfin/Navidrome montan `media/` RO, HTTPRoute interna `*.athanor.local` + Tailnet. Roku: `http://jellyfin.athanor.local` (puerto 80), nunca `https` (CA privada no validable en RokuOS). DNS LAN: DHCP → Blocky `.242` (wildcard → `.241` verificado con `dig @.242`).
- Headscale off-LAN: `server_url https://vpn.athanor.fyi` (LE, Android confía), MagicDNS `ts.athanor.fyi`, ruta `192.168.100.0/24` vía `tag:router`, ACL `tag:server:4533/8096`. Gap: `override_local_dns=false` → off-LAN no resuelve `*.athanor.local`; falta split-DNS tailnet → Blocky (follow-up headscale-access, no bloquea LAN).
- Exposición: `website-exposure.md:16-17` — privado Tailnet ONLY, nunca `external-gateway`; interna `.local` alongside solo por conveniencia LAN.

## Orden de slices
`data (L0) → torrent-plane (L1) → prowlarr (L2) → radarr (L3a movies-first) → jellyfin (L4)`; Sonarr/Lidarr/Navidrome fase 2 cookie-cutter del mismo shape. Un manifiesto escrito sin L0 repite trabajo en todos los apps.
