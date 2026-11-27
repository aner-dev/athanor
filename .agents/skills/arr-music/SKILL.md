---
name: arr-music
description: >
  Trigger: lidarr, navidrome, beets, picard, FLAC, musicbrainz, feat/lidarr.
  L3b del arr-stack: split tag-writer, work-level clásico, scans RO.
  Sin MATERIAL secreto.
license: Apache-2.0
---

# Music (Lidarr + Navidrome)

Scope: homelab repo only. Lidarr importa, Beets/Picard enriquecen sin VPN, Navidrome solo lee. Curation no quema VPN.

## Invariants
- `downloads/` ≠ library root, mismo FS. Lidarr trackea por path absoluto (`lidarr.db`, sin hash) — **solo Lidarr mueve/renombra**.
- Split: `Write Tags: Never` si Beets escribe; `import.move/copy: no`. Clásico exige `work/mb_workid/movement` (Classical Extras).
- Import: álbum ≥80%, peor track ≥60%, `recording_id` peso 10. Metadata 3 cachés.
- Navidrome RO: `Album Artist` + `Various Artists/COMPILATION=1` obligatorios; `ScanOnStartup true`, `Schedule 0`, watcher RO, `PurgeMissing: never`; métricas opt-in.

## Procedimiento
1. Lidarr (FLAC, secondary types, CF) → Beets/Picard en sitio (sin mover) → Navidrome escanea mismo PVC RO.
2. Corrección de álbum partido = trabajo de Beets/Picard, nunca rename manual (huérfana DB).

## Surface traps (verified live 2026-11-25, Navidrome 0.64.2)

Cinco trampas que **no dan error**, solo resultado vacío. Detalle y evidencia:
`odd/tasks/navidrome-music-surface.md` (L5, L17).

1. **`PlaylistsPath` es un glob, no un directorio.** Se evalúa contra `MusicFolder`
   (default `.:**`). Una ruta absoluta no matchea nada y el scan no se queja.
2. **Los `.nsp` van DENTRO de `MusicFolder`.** Un mount fuera de él es invisible.
   El `mkdirat EROFS` de un mount anidado se evita creando el directorio antes
   en el PVC (`media/music/playlists`, owner 568) — no evitando el anidamiento.
3. **`--preserve-modtime` derrota al scan incremental.** Tras taguear, Navidrome
   cree que el archivo no cambió: hace falta `touch` y después `fullScan=true`.
4. **El género vive en `media_file.tags` (JSON), no en la columna `genre`**, que
   queda NULL. Cualquier lector que use solo la columna pierde el período.
5. **`playlist.song_count` es caché.** La smart playlist se evalúa al acceder:
   `song_count=0` en DB puede convivir con `songCount:3` por API. Nunca verificar
   por DB.

## Período de una obra = veredicto crítico, no derivación
`genre` se escribe desde un veredicto con actor + publicación + fecha; una obra sin
veredicto queda **sin** período. Aplicador: `~/code/music-data-acquisition`
(`python3 cli.py apply-period --store verdicts/works.jsonl ...`). No dejar que el
plugin `musicbrainz` de beets escriba `genre` (`genres: no`): su vocabulario no es
el período. Fuentes: `docs/research/classical-period-critical-sources.md`.
