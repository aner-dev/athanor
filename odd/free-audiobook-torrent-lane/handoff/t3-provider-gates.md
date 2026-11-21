# T3 handoff — provider gates and named G4 artefact

## Gate table (evidence only; no row ticked)

| Candidate | G1 binding | G2 alive | G3 seed obligation | G4 named gap | G5 domains |
|---|---|---|---|---|---|
| **Internet Archive** | PASS — Prowlarr Indexers `internetarchive.yml` | 2025-08-24 migration-only commit, still in master tree | **None**: `type: public`, `downloadvolumefactor: 0`; repo criteria says IA is free of ratio obligations | **Named**: see artefact below | 1 — `https://archive.org/` |
| LibriVox | ABSENT — no definition in v11 or native C# | N/A | N/A | Reached through IA binding | none |
| Audiobook Bay | FAIL — no definition | N/A | Not reached | N/A | N/A |
| MyAnonAMouse | PASS but private, ratio ≥1.0, 72 h seed, VPN-parity requirement | 2026-11-18 | Not satisfiable with Prowlarr-direct / qBit-via-gluetun | N/A | 1 |
| Generalist trackers (1337x, TPB, etc.) | PASS for audiobook categories | varies | varies | **Out of scope**: copyrighted audiobooks, not free/public-domain | many |

Query constraint for the IA binding: searches must include `format:("Archive BitTorrent")`; `seeders`/`leechers` are hardcoded `1`, not tracker stats. Egress will be exactly one FQDN from the definition.

## G4 artefact (named, not ticked)

- **Work:** *The Legends of the Jews, Volume 4* — Louis Ginzberg.
- **IA item:** `legendsjewsvol4_1705_librivox`.
- **Torrent:** `legendsjewsvol4_1705_librivox_archive.torrent`, BTIH `26e88899541a26f868b03cdc9e53f2e658559c30`.
- **Runtime:** 13:16:23 (47783 s). **Audio:** 25 × 128Kbps MP3 = 764,651,571 B (T4 ingest contract), or 2 M4B = 384,040,978 B (deferred live-probe alternative).
- **License:** CC Public Domain Mark 1.0.
- **Fit:** Jewish legends / Talmud, section *Teacher of the Kabbalah*; closest free, torrent-available substitute for the Scholem research line.

## Decision boundary

G4 is now **named** but the admission row is **not ticked**. Per `docs/guides/torrent-provider-criteria.md`, only the operator ticks a provider. No CNP, `toFQDNs` rule or workload change is derived from this handoff.

## Sources

- Prowlarr Indexers definition `internetarchive.yml` (master tree).
- `https://archive.org/metadata/legendsjewsvol4_1705_librivox`
- `https://librivox.org/the-legends-of-the-jews-volume-4-by-louis-ginzberg/`
- `docs/guides/torrent-provider-criteria.md`
