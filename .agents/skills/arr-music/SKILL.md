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
