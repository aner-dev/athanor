# Research: qBittorrent WebUI — VueTorrent vs qui

Date: 2026-11-09. Slice: `feat/qbittorrent-server`. Scout: web (primary sources).
Premise corrections: canonical repo is `VueTorrent/VueTorrent` (org, `WDaan` = release author); `qui` official repo is `autobrr/qui` (getqui.com) — no `AuthoredEntropy` fork found.

## Mechanism (qBittorrent owns it)

qBittorrent ≥4.1.0: `WebUI\AlternativeUIEnabled=true` + `WebUI\RootFolder=/path` (or Tools→Preferences→WebUI). Ref: https://github.com/qbittorrent/qBittorrent/wiki/Alternate-WebUI-usage. Everything VueTorrent depends on this; qui does NOT (separate app over `/api/v2`).

## VueTorrent — static skin, not an app

- What: "WebUI (think of it as a 'visual skin') that uses qBittorrent's WebAPI… Everything compatible with the classic WebUI will work". No own auth/state; inherits qBit login. Ref: https://github.com/VueTorrent/VueTorrent
- Compat: badge `qBittorrent 4.4+`, "Optimized for the latest"; CHANGELOG gates features on qBit 5.2.0+ (API key #2784, shareLimitAction). OK if slice pins 5.x.
- Install (3 ways, one is a container): (a) `vuetorrent.zip` + `RootFolder` (dir MUST contain `public/`, else "Unacceptable file type"), (b) LSIO docker-mod `DOCKER_MODS=ghcr.io/vuetorrent/vuetorrent-lsio-mod:latest` → `/vuetorrent` — **only `lscr.io/linuxserver/qbittorrent` image**, (c) git `latest-release`/`nightly-release`. Ref: Installation wiki.
- Without touching qBit: serve with nginx + proxy `/api` (`root /opt/vuetorrent/public` + `location /api { proxy_pass http://127.0.0.1:WEBUI_PORT; }`, also Caddy/Apache). Only variant deployable as a separate Deployment without editing qBit config (auth still qBit's). Ref: Alternative-Installation-Methods wiki.
- Multi-instance: NOT supported (one WebUI per qBit; optional backend only moves settings server-side, no instance fan-out). Inference from architecture (`vuetorrent-backend` routers `config/`, `qbit/`, `update`); no explicit doc statement.
- State: active (7.0k stars, ~90 open issues, push 2026-11-08, GPL-3.0, not archived). Churn risk LOW.

## qui — separate multi-instance app

- What: "runs as one binary and connects to one or more qBittorrent instances over the Web API… Multi-instance support is optional". Features: base URL, OIDC, reverse proxy, backups, automations. Only orphan-scan/hardlink/path automations need local filesystem access to qBit. Ref: https://getqui.com/docs/intro/
- Compat: baseline qBittorrent 4.3.9+, feature table to 5.3.0 (subcats 4.6+, .torrent creation 5.0+, tracker health 5.1+, share-limit 5.2/5.3); capability detection disables UI. Auth note: qBit API key (5.2+) uses `Authorization` and CLASHES with reverse-proxy Basic Auth. Ref: compatibility page.
- Deploy: image `ghcr.io/autobrr/qui`, port 7476, `/config` (sqlite `qui.db` or Postgres via `QUI__DATABASE_ENGINE=postgres`+DSN), multi-arch. No official chart (third-party only). Real app-template precedent exists in the wild (deedee-ops home-ops qui helmrelease). Refs: docker docs, artifacthub alexmorbo-qui.
- Auth/hardening (owns a Secret decision): first-boot admin at `/api/auth/setup` (first client wins → race to lock), session cookie, `X-API-Key`, optional OIDC, `sessionCookieSecure`, `allowedHosts` (rebind block, ignores `X-Forwarded-Host`), 5 logins/min rate-limit, `authDisabled` needs CIDR allowlist + explicit ack. `sessionSecret` rotation BREAKS stored credential decryption. Ref: configuration reference.
- State: very active but young + aggressive cadence (created 2025-08-04, ~v1.33 2026-10, 4.8k stars, 135 issues, `develop` default, `collaborators_only` PRs, GPL-2.0, **paid premium custom themes**). Churn risk HIGH vs VueTorrent.

## Verdict for this stack

- **Slice `feat/qbittorrent-server`: NEITHER.** Ship stock WebUI first; UI is QoL, not function. VueTorrent = near-add-on later (initContainer/ConfigMap zip + `public/` + runtime preference — but `AlternativeUIEnabled`/`RootFolder` are runtime state written by qBit, NOT declarative env: GitOps drift unless decided explicitly; no env var found, LSIO or upstream). qui = NEW app (Deployment+Service+PVC/sqlite+route+auth+Secret via ESO, new Cilium edges) = own slice AFTER torrent-plane, not an add-on.
- If QoL pressure wins: VueTorrent first (cheap, low churn, inherits auth), qui only when multi-instance or OIDC/automations justify a second workload + Secret + policy surface.
- Open repo check (not verified by web scout): which qBit image the repo will pin (LSIO vs hotio) decides whether docker-mod is even valid.

## Gaps

- VueTorrent "no multi-instance" is architectural inference, not an explicit doc line.
- qui newest version cited (v1.33.x, 2026-10-21) from docs blog, not `releases/latest`.
- qBit image choice (LSIO vs hotio) unverified — repo-side check.
