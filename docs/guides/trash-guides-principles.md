# TRaSH-Guides principles — theoretical foundation (arr-stack)

Status: Reference (human + agentic). Source: `TRaSH-Guides/Guides` (`trash-guides.info`, MIT, active 2026-11-08) + athanor adaptation.
Scope: Theory, architecture, daily usage, manual CLI dev-ops. Shapes, not secret values. No MATERIAL secreto.
Companion: `docs/guides/arr-stack-standards.md` (athanor shapes L0→L4), `docs/guides/arr-stack-pending-operations-analysis.md` (hard gaps + skill backlog).

> Cómo leer esto: cada principio tiene **Rule** (English, agent-executable) + **En criollo** (Rioplatense, para vos, humana). Los agentes ejecutan la Rule; vos repasás el criollo hands-on.

## 0. Canonical order (TRaSH Getting-Started)

Rule: `folders → download client → arr apps (Radarr first) → Prowlarr → media server`.
Source: `upstream:docs/Getting-Started/index.md`, `upstream:docs/.pages` order (`Home → Getting-Started → Radarr → Sonarr → Prowlarr → File-and-Folder-Structure → Downloaders → …`).

En criollo: aunque parezca al revés, los indexers van DESPUÉS de los arrs. Prowlarr sincroniza indexers *hacia* Radarr/Sonarr, así que esos tienen que existir primero. Si ponés Prowlarr antes, no tiene a quién syncar.

Intra-app order (Radarr/Sonarr mirror, 10 slots in `docs/Radarr/.pages`):
`Quality-Settings-File-Size → recommended-naming-scheme → setup-quality-profiles (+anime/french/german variants) → import-custom-formats → update-custom-formats → collection-of-custom-formats → Tips/`

Rule: never invert — size limits prevent fakes, naming prevents loops, profiles consume both.

## 1. Filesystem theory (la fundación)

Sources: `docs/File-and-Folder-Structure/Hardlinks-and-Instant-Moves/`, `/Examples/`, `/Check-if-hardlinks-are-working/`, `/How-to-set-up/`.

Rules:

1. One filesystem, or nothing works. No hardlink across filesystems, no hardlinked directories, exFAT excluded.
2. One group: per-app-user + shared group + `UMASK 002` (dirs 775/files 664), or single-user `022`. `000` forbidden.
3. Layout is declarative: single `/data` with `torrents/{complete,incomplete}` + `media/{movies,tv,music}`. Athanor: single PVC `longhorn-media-retain` (replica 1, xfs, Retain) — `docs/guides/arr-stack-standards.md: L0`. Splitting PVCs degrades import to 2x copy + breaks seeding.
4. Prove by effect: `Check-if-hardlinks-are-working/` = post-setup gate, 3 terminal methods. Never assume.

En criollo: el hardlink no es una copia, es el mismo inode con dos nombres. Ocupa lugar una sola vez y se libera recién cuando borrás TODAS las referencias. Si tocás un lado, tocás el otro. Por eso el seedeo puede seguir mientras Jellyfin ya reproduce: son el mismo bloque en disco. Y por eso si separás en dos filesystems el truco muere y el import se vuelve copia lenta 2x.

Athanor mapping: `568:568 + fsGroup 568 + umask 002` (`apps/media/qbittorrent/base/helm-release.yaml`), `longhorn-media-retain` único `/data`, managers RW / consumers RO.

## 2. Download client before the arr

Source: Getting-Started §2 + `docs/Downloaders/.pages` (qBittorrent, SABnzbd, Deluge…).

Rule: configure categories + paths BEFORE adding the client to the arr, so hardlinks + instant moves work from the first import.

Athanor L1 (`torrent-plane` skill): gluetun firewall = kill-switch, nunca se desactiva. Sin VPN = sin internet por netns — sirve para probar storage/CNP sin filtrar IP. `FIREWALL_INPUT_PORTS` para sidecars k8s, `FIREWALL_OUTBOUND_SUBNETS` sin pisar el túnel. Port-forward = POST loopback `127.0.0.1:8080/api/v2/app/setPreferences`, solo compartiendo netns.

## 3. Quality > Custom Formats > everything else

Sources: `Radarr-Quality-Settings-File-Size`, `radarr-setup-quality-profiles.md`, `Radarr-collection-of-custom-formats`, `docs/json/` (CF data + `trash_id`).

Rules:

1. Quality trumps all. Quote: "Custom Formats are made to fine-tune your Quality Profile. Generally, quality trumps all."
2. Profile families (Radarr): `HD Bluray+WEB`, `UHD Bluray+WEB`, `Remux+WEB 1080p`, `Remux+WEB 2160p`. Device/player matrix decides, not taste. HD 6–15 GB/1080p; Remux 20–40 GB changes how many fit in 810 GB.
3. CFs are per-profile, not global (Radarr) → each profile is an independent blast radius.
4. Score algebra, not vibes: `0` = informational only; Minimum CF Score = hard reject gate; avoids at `-10000` (never `-10`, so even all positives stay below minimum); `Upgrade Until CF Score = 10000` = max-possible sentinel.
5. Disable BR-DISK explicitly; move desired quality to top.
6. File-size limits are numeric tables — prevent low-quality/fake releases.
7. Recyclarr/Guide-Sync (`/Guide-Sync/`) = the GitOps way to sync CFs/profiles. `Full Sync` makes Prowlarr SSOT and collides with later config-as-code — decide before click-ops.

En criollo: primero elegís CALIDAD (qué resolución/peso querés), después ajustás con CFs (qué release preferís adentro de esa calidad: qué grupo, qué audio, qué HDR). El score no es gusto, es aritmética: cada CF suma o resta, y hay un umbral mínimo que rechaza todo lo que no llega. El `-10000` es para que un "evitar" mate al candidato aunque todo lo demás sea perfecto.

## 4. Naming prevents loops

Source: `Radarr-recommended-naming-scheme`, Sonarr mirror.

Rule: Jellyfin-flavoured tokens. Radarr folder `[imdbid-tt…]/[tmdbid-…]`, Sonarr `[tvdbid-…]` (Jellyfin has no IMDb on shows); ID better in FILE than folder (folder is created at add-time, sometimes ID-less); filter reserved `< > : " / \ | ? *`; Sonarr `Season {season:00}`, never `S01`. Stated purpose: prevent download loops.

## 5. Prowlarr = single owner of indexers

Source: `upstream:docs/Prowlarr/index.md` (only 3 guides; rest delegated to `wiki.servarr.com`), `docs/research/qbitrr-jackett.md:21-34` (Prowlarr SSOT L2, Jackett rejected).

Rule: indexers live in Prowlarr, never duplicated per-arr. Sync Levels: `Add and Remove Only` vs `Full Sync`. Boundary: Prowlarr does NOT sync download clients — qBit is configured in each arr.

En criollo: un solo lugar donde cargás trackers. Si los cargás en cada arr por separado, divergen y un día no sabés cuál anda.

## 6. Daily usage (lo que vas a tocar todos los días)

- `RssSync` / automatic search → queue → history (`pageSize, sortKey=date, sortDirection=descending`).
- Queue triage: `GET /queue`, `DELETE /queue/{id}?removeFromClient=true&blocklist=false`.
- Health: `GET /health` — empty array = healthy. `GET /system/status`, `/qualityprofile`, `/rootfolder`, `/downloadclient/test`.
- Actions are `POST /command` with named payloads: `SeriesSearch`, `EpisodeSearch`, `MissingEpisodeSearch`, `MoviesSearch`, `MissingMoviesSearch`, `RefreshMovie`, `RssSync`.
- Prowlarr: `/api/v1/indexer/testall`, `/application/action/sync`, `/search?query=&type=`.
- Wanted (Bazarr base inconsistent across sources — verify against instance): `/api/{movies,episodes}/wanted`.

Auth everywhere: header `X-Api-Key`. Never in chat/logs. Athanor: read from OpenBao/ESO contract, never `.env` in clear.

## 7. Manual CLI dev-ops (para practicar hands-on)

Canon: `Sonarr/Sonarr: src/Sonarr.Api.V3/openapi.json` (313 KB), `Radarr/Radarr: src/Radarr.Api.V3/openapi.json` (310 KB). Versioned with code — replaces any curated doc.

```bash
# health (empty = sano)
curl -s -H "X-Api-Key: $SONARR_KEY" "$SONARR_URL/api/v3/health" | jq .
curl -s -H "X-Api-Key: $RADARR_KEY" "$RADARR_URL/api/v3/system/status" | jq '{appName, version, authentication}'

# queue + history
curl -s -H "X-Api-Key: $SONARR_KEY" "$SONARR_URL/api/v3/queue?page=1&pageSize=20" | jq '.records[] | {series, episode, status}'
curl -s -H "X-Api-Key: $RADARR_KEY" "$RADARR_URL/api/v3/history?pageSize=10&sortKey=date&sortDirection=descending" | jq .

# trigger (POST /command)
curl -s -X POST -H "X-Api-Key: $SONARR_KEY" -H 'Content-Type: application/json' \
  "$SONARR_URL/api/v3/command" -d '{"name":"RssSync"}' | jq .
```

Skill anatomy to copy (from `jmagar/claude-homelab`, 87★): `SKILL.md` (frontmatter `name/description` + MANDATORY INVOCATION) + `scripts/<svc>.sh {search|exists|add|remove|config}` + `references/{api-endpoints,quick-reference,troubleshooting}.md` + JSON-only output. Secrets: replace their `~/.env` with OpenBao read. Troubleshooting table pattern from `ddnetters/homelab-agent-skills` (stuck 100%, no results, path-not-exist, import-failed PUID/PGID).

MCP contract to copy (from `aplaceforallmystuff/mcp-arr`, 240★, 55 tools): `arr_status`, `arr_search_all`, per-app `get_queue/get_health/get_calendar/get_naming/get_tags/review_setup`, `trash_list_profiles/trash_get_profile/trash_list_custom_formats/trash_compare_profile/trash_compare_naming`. Copy the tool contract, not the code.

## 8. What NOT to copy + known gaps

- OS lanes (`How-to-set-up/{Synology,TrueNAS,Unraid,Windows,Dockstarter,Native}`) — irrelevant to k8s.
- `Sonarr-Release-Profile-RegEx` — EOL, redirected to `sonarr-v3-eol.md`.
- Screenshot click-paths ("screenshots aren't 100% up to date") — brittle for agents, keep as human ref.
- `docs/updates.txt` (138 KB changelog), promos, Plex-only bits.
- Lidarr: TRaSH has ZERO guides → use Davo's Community Guide + `wiki.servarr.com`. Bazarr: scoring only → `wiki.bazarr.media`.
- No official TRaSH AI/agent repo exists (org has only `Guides` + `Synology-Templates`). Everything agentic is community, fine-grained, `export KEY=`-style — adapt secrets to ESO.
