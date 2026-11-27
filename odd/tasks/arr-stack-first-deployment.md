# ODD Foundation: arr-stack first deployment — 7 blocking constraints

**Status:** Active — worktree feat/arr-stack creado 2026-11-09, base forgejo/main@ba00ca0c. Decisiones 1-4/6 DECIDED por usuario 2026-11-09; VPN provider pending; 5/7 parciales.
**Authorized by:** user 2026-10-12 (save foundation questions now, rationalize + execute later; VPN discussion continues separately).
**Scope:** decision checklist only. No app manifests, no chart installs, no secrets values in this file.
**Normative refs:** ADR-047 (4-bucket taxonomy, `athanor-media` = re-downloadable, no offsite backup), ADR-012 (bind-mount `/home/.system/longhorn` → `/var/lib/longhorn`), ADR-040/041 (Cilium namespace-prefixed matchLabels + intra-ns baseline), ADR-045 (label SSOT in Kustomization), ADR-072 + `docs/conventions/kustomize-overlays.md` (base = shape, overlays = instance-only), ADR-015 (version pinning), `docs/conventions/path-registry.md`, `docs/conventions/dns-subdomains.md` (`*.athanor.local` → `.241` internal-gateway).

## Mandatory gate for the future worktree

The coordinator of the `arr-stack first deployment` ODD MUST read this file first and resolve all 7 items to DECIDED before writing `apps/<arr-app>/base/*`. An UNDECIDED item blocks its dependent app.

## The 7 foundational constraints (4 DECIDED 2026-11-09, 3 parciales/pending)

### 1. Single shared volume + hardlink topology — [DECIDED 2026-11-09]
- Verdict: single PVC longhorn-media-retain (replica 1, xfs, Retain, allowVolumeExpansion) con subPath incomplete/complete/media. Q2e exige mismo filesystem; partir PVCs duplica espacio y rompe seeding; Retain protege library de borrado en upgrade helm.
- Question: one shared filesystem for qBittorrent + all *arr (`/data` with subpaths) so hardlinks + atomic moves work, or separate PVCs?
- Why blocking: separate volumes = 2x space per import + slow copies; changes touch every arr app at once.
- Decide: volume backing (Longhorn 1-replica vs local-path/hostPath), mount root, subpath map.

### 2. Path taxonomy + library layout — [DECIDED 2026-11-09 movies-first]
- Verdict: /data/torrents/{complete,incomplete} + /data/media/{movies,tv,music} (music reservado fase 2). Consumers RO, managers RW. Jellyfin primero con 5 pelis ROI.
- Question: canonical `/data/torrents/{complete,incomplete}` + `/data/media/{movies,tv,music,audiobooks}`? Read-only mounts for Jellyfin/Navidrome, read-write for *arr?
- Why blocking: path changes force re-mapping of Sonarr + Radarr + Lidarr + qBit + consumers simultaneously.
- Decide: exact category list (start with music-only for Navidrome classical-FLAC vertical?), consumer mount modes.

### 3. UID/GID + umask identity — [DECIDED 2026-11-09]
- Verdict: UID:GID 568:568 + fsGroup 568 + umask 002 (dirs 775/files 664), per-app user + grupo compartido (convención bjw-s/TRaSH).
- Question: single media identity (e.g. 568) + `fsGroup` + `umask 002` across qBit + *arr + consumers?
- Why blocking: mismatched writers cause chronic "permission denied" on import; post-hoc chown on FLAC libraries is destructive-adjacent.
- Decide: UID:GID, `runAsUser/runAsGroup/fsGroup`, umask, chart `securityContext` pattern.

### 4. StorageClass, capacity, lifecycle — [DECIDED parcial 2026-11-09]
- Verdict: SC media-retain para /data, sqlite de cada app en longhorn-strict-local aparte; incomplete/ sin backup + limpieza qBit/cron, complete/ snapshots only, media/ Retain + snapshots. Disco /home 810GB (ADR-012), CPU/RAM hardware-limits ≤8000m/28Gi. VPN provider pending.
- Question: which StorageClass for `/data`, initial sizes, growth headroom on 810GB home partition, retention for `incomplete/`?
- Why blocking: Longhorn replica-3 triples every FLAC byte; `athanor-media` is re-downloadable with no offsite backup per ADR-047 — must be explicit.
- Decide: StorageClass + replica count (never 3 for media), quotas, what goes to S3 vs stays on PVC, what is never backed up.

### 5. VPN topology + secret model — [UNDECIDED]
- Question: `gluetun (WireGuard) + qBit bound to its network with kill-switch`, port-forward provider, which secrets (VPN creds, Prowlarr API, indexer keys, qBit auth) live in OpenBao paths per ADR-007 via ExternalSecret/SOPS?
- Why blocking: qBit without kill-switch leaks home IP to public swarms; secret values must never land in manifests (names only).
- Decide: provider, WireGuard vs OpenVPN, port-forward port handling, secret names + paths (values excluded).

### 6. Network exposure + policy + DNS — [DECIDED 2026-11-09]
- Verdict: Tailnet + LAN para consumers (Jellyfin/Navidrome con *.athanor.local + Tailnet), *arr/qBit sin HTTPRoute (Tailnet-only o port-forward). Roku sin cliente Tailnet y sin CA privada necesita http LAN; website-exposure permite interna alongside.
- Question: *arr + qBit internal-only (no Gateway route), only Jellyfin/Navidrome get `*.athanor.local` routes? Cilium CNP per namespace per ADR-040/041, zone labels, Blocky entries?
- Why blocking: exposing Sonarr/Radarr/qBit publicly widens attack surface for zero benefit; policy retrofit after deploy means rewriting every CNP.
- Decide: which services get HTTPRoute, namespace list + zones, CNP mold (follow ntfy pattern), DNS names.

### 7. Flux/overlay/pinning + single-node budget — [UNDECIDED]
- Question: `base/` shape vs `production/` instance-only values per overlay contract, chart version pins per ADR-015, label SSOT per ADR-045, CPU/RAM requests/limits per `hardware-limits.md` on single node?
- Why blocking: env values leaking into `base/` break the laptop test and force multi-app rework; unpinned charts drift under Flux.
- Decide: per-app chart + pin, overlay file list, resource limits, layer aggregator entries, scrape/label compliance.


## Headscale off-LAN access — [DECIDED 2026-11-09, gap DNS documentado]
- server_url https://vpn.athanor.fyi (LE pública, Android confía), MagicDNS ts.athanor.fyi, ruta 192.168.100.0/24 vía tag:router aprobada, ACL tag:server 4533/8096 anticipa media (Navidrome/Jellyfin).
- Gap: dns.override_local_dns=false → off-LAN no resuelve *.athanor.local (solo Blocky .242 lo sabe). Se necesita split-DNS tailnet → Blocky para .athanor.local. Follow-up en headscale-access, no bloquea deploy LAN (Roku por http://jellyfin.athanor.local vía .242→.241 verificado con dig).

## Operating model: burst torrenting (DECIDED 2026-10-12)

- Model: 1-month VPN for massive burst, not 24/7 subscription. User torrents in batches, not hundreds of GB every month.
- Stack stays deployed; `gluetun + qBit + Prowlarr + *arr` idle with kill-switch blocking (no VPN = no internet) when burst is off. Jellyfin/Navidrome + `/data/media` stay always up.
- Burst protocol: pre-load wantlist (Lidarr) + free storage BEFORE paying; burn the paid month on download first weeks, seed to min 1.0 ratio or 72h, then power off torrent plane.
- Cost rule: ≤4-5 active months/year => monthly tickets win over annual plan; re-evaluate if cadence becomes continuous.
- Tracker etiquette is normative: rare classical swarms need long seed; hit-and-run risks bans on private trackers and kills public swarms.

## Sub-topic: ethical burst + pre-VPN plan (DECIDED 2026-10-12)

- Thesis: with a good pre-VPN plan, ethical behavior and personal goal are compatible. Ethics = maximum offer while present, not guaranteed 1.0 on every torrent.
- VPN clock burns only on swarm traffic (qBit download + seed via gluetun). Curation does NOT burn VPN: MusicBrainz/Picard/Beets lookups, Lidarr matching, Navidrome scans, retagging, edition comparison are plain HTTPS and run all year for free.
- Pipeline split: `qBit with VPN -> complete -> Lidarr import -> Picard/Beets enrichment without VPN -> Navidrome`. Only re-acquisition of a better edition re-burns VPN.
- Seed physics: download time = size/downlink; seed-to-1.0 time = size/uplink. Home asymmetry (10-20x) makes seeding 10-20x longer than downloading by design (tit-for-tat). No shortcut exists.
- Max contribution during burst: port-forward (be connectable), no upload caps in qBit, 24/7 uptime, Ethernet, prioritize swarms with leechers. On rare classical with zero leechers, time passes without bytes — time-based rules (72h/weeks) govern, not ratio.
- Public vs private: public has no ban (2 months 24/7 already top-contributor vs hit-and-run majority); private enforces ratio + time (warnings/bans). Never seed without VPN to compensate — no VPN = no seed.
- Sizing: 1 month suffices for bulk download of a prepared wantlist (300-500GB core); month 2 covers long-tail rare + corrections + seed debt. Month 3 back-to-back is idle seeding with diminishing returns — prefer pause, curate offline, re-burst in ~6 months. Buy 1 month, extend at day 25 only if queue >30% pending or key ratios <0.5.
- Polymath library goal: 1-2 VPN months buy raw material; multi-year offline curation builds the optimized art/science library. Do not burn paid VPN time on curation.

## Sub-topic: VPN selection constraints (DECIDED 2026-10-12)

Research snapshot 2026-10-12 — re-verify official monthly-ticket price + PF docs before purchase. Sources: gluetun PF wiki, AirVPN site, Proton PF support docs, Windscribe PF KB (see chat transcript for URLs).

### Unskippable (knock-out; fail one = discarded for *arr)

1. P2P explicitly allowed in ToS (not merely tolerated).
2. Port-forwarding usable headless with gluetun: native auto (`VPN_PORT_FORWARDING=on`: PIA, ProtonVPN, Perfect Privacy, PrivateVPN) OR static manual (AirVPN: up to 20 user-reserved ports set into qBit). "No forwarding offered" = out.
3. WireGuard/OpenVPN via .conf credentials without proprietary GUI app (gluetun-compatible provider).
4. Listed in gluetun providers wiki (Nym/SPN absent = out for qBit).
5. Unlimited bandwidth, no P2P throttle.
6. 1-month ticket available (burst model prices on single-month ticket, not amortized 3-year €/mo).
7. Kill-switch compatible: gluetun firewall + no IPv6/DNS leak with provider (block or support IPv6 explicitly).

### Scoring (rank, do not knock out)

- Static vs ephemeral port (static survives months-off bursts; ephemeral 7-day renewal loses).
- P2P coverage: all servers vs subset (Proton: p2p subset only, filter `PORT_FORWARD_ONLY`).
- Monthly-ticket price vs long-term price; ownership/jurisdiction/audit lens (Hated One: Kape-owned = fail).
- Torrent reputation: tracker allowlists, qBit/DHT behavior, speed.

### Candidate snapshot (research, not purchase order)

- AirVPN: PASS all unskippables. P2P everywhere, free PF: 5 static ports for accounts created after 2023-06-24 (managed ONLY via Client Area /ports/, no API), WireGuard, ~EUR 7 single month / ~EUR 2.75/mo longest term. Cons: Italy (14-eyes), no published no-logs audit, small network. Best cheap+functional fit; port reservation is lost when the plan lapses (re-reserve each ticket; no idle-month survival).
- ProtonVPN Plus: PASS with friction. Native gluetun NAT-PMP PF, audited Swiss, but p2p-subset servers only + dynamic port + pricier (guide cites ~USD 4.49/mo easy path). Pick if audit matters over price.
- PIA: PASS technical, FAIL ethical filter for this operator. Native PF, P2P everywhere, cheapest long-term (~USD 1.99/mo), but Kape-owned (Express/CyberGhost family) — discarded under Hated One ownership lens unless budget overrides.
- Windscribe Pro: CONDITIONAL PASS. Ephemeral PF 7 days on Pro monthly/yearly only (Build-A-Plan excluded); permanent PF needs paid Static IP extra. P2P on most paid locations (in-app icon authoritative). Extra cost + renewal friction kills USD 2 goal — verify math before considering.
- Mullvad: FAIL (PF removed 2023). Excellent privacy, useless for seeding.
- NymVPN / Safing SPN: FAIL (no PF, no gluetun, slow/small exit, P2P discouraged). Keep for browsing threat model only.
- Still to check to complete matrix: IVPN (expected FAIL no-PF control), Perfect Privacy (expected PASS overpriced ~EUR 12/mo), OVPN.com + hide.me (verify PF + single-month price + gluetun). Out without review: Nord/Surfshark/Express/CyberGhost (no PF for seeding).
- Purchase rule: run per-provider source_check on official monthly price + PF doc immediately before buying; do not buy annual upfront. Buy 1 month, extend at day 25 only if queue >30% pending or key ratios <0.5.

## Next step (not this file)

Second flow `arr-stack baseline deploy` installs only `gluetun + qbittorrent + prowlarr + one *arr` (music-first: Lidarr) + one consumer (Navidrome) against the 7 decisions above. Full *arr sprawl (Sonarr/Radarr/Overseerr) is phase 2.

- L-2026-11-09 — Usuario autorizó DECIDED: storage single PVC Retain + subPath, Tailnet+LAN para consumers, movies-first Jellyfin 5 pelis ROI, VPN provider pending (re-verificar antes de comprar), acceso off-LAN vía headscale clave (server_url vpn.athanor.fyi, MagicDNS, gap split-DNS documentado).
