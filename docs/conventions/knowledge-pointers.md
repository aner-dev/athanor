# Knowledge Pointers — what this repo consumes from the PKM vault

**Status:** active convention
**Date:** 2026-11-26

## Purpose

`~/pkm` owns knowledge and criteria. This repo owns implementation and infrastructure.
Neither copies the other. This file records **what homelab consumes** from the vault, so
an agent working here knows where judgement lives and what it must never re-derive.

Rule and format: `~/pkm/.agents/conventions/pointers-entre-repos.md`. Index of the music
domain: `~/pkm/MOC fuentes de musica.md`.

## What homelab consumes

| What | Canonical path | Consumed by |
|---|---|---|
| Work-by-work acquisition targets (performer, label, catalogue number, tiered verdict) | `~/pkm/notes/guia-escucha *.md` | the classical acquisition pipeline (see ADR-159) |
| Source census and vocabulary (tier, axis, licence) | `~/pkm/SSOT music data.md`, `~/pkm/vocabulario fuentes y recepcion.md` | music-data-acquisition |
| Harness operating contract for agents | `~/pkm/docs/guia-harness-musica-agentes.md` | any agent touching music data |
| Listening protocol and session design | `~/pkm/protocolo de escucha activa.md` | out of scope for this repo; named so nobody rebuilds it here |

## Prohibitions

1. **Never store a verdict.** The vault is the single source of truth for what is worth
   acquiring. A cached wantlist is disposable and regenerated; it is never authoritative.
2. **Never promote an aggregate to evidence.** Community ratings, pageview counts and
   forum consensus are the popular axis. They do not become a critical verdict in code,
   in logs, or in an ADR.
3. **Never scrape a source whose licence says cite-and-snapshot without redistribution.**
   A 403 from a publisher is a boundary, not a bug to route around.
4. **Never substitute a missing edition.** If the named recording is not available, the
   pipeline reports "not found". Substituting a different performance silently breaks the
   vault's evidence chain.
5. **Never copy a vault note into this repo.** Point to it by absolute path with the date
   it was verified; see the pointer standard above.

## Related ADRs

- `docs/adr/159-no-lidarr-for-classical-music.md` — classical acquisition bypasses Lidarr.
- `docs/adr/123-soulseek-lane-engine-choice.md` — `slskd` + `soularr`, narrowed by 159
  for the classical case.
- `docs/adr/114-arr-stack-media-storage.md` — media storage rules.

*Created 2026-11-26. Uncommitted at time of writing: this repo requires GPG-signed
commits with a human author (AGENTS.md line 48), and work happens outside the principal
checkout.*
