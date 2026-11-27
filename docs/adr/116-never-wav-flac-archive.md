# ADR-116: NUNCA WAV — FLAC como archivo maestro

- **Status:** Proposed
- **Date:** 2026-11-11
- **Deciders:** Aner
- **Technical Domain:** arr-stack media

## Context

Melomanía + arr-stack: 50 discos barroco + prog, KZ Castor Silver Harman, NVMe 1TB ~800GB libres, burst VPN €7. Creado para no perder contexto, INDEX se actualiza al promover.

## Decisión

NUNCA almacenar ni torrentear WAV. Formato maestro: FLAC 16/44.1. Hi-Res 24/96 solo si el master nació hi-res. Móvil: transcode a Opus 160 desde ese FLAC (Navidrome).

## Rationale

- WAV = PCM crudo. FLAC = mismo PCM bit-perfect comprimido ~40-55% + tags Vorbis + checksum MD5 interno + `flac -t` validable. Decodificados alimentan bit por bit lo mismo al DAC. Cero diferencia audible.
- WAV no tiene tags estándar, no tiene checksum, pesa 635MB/hora (16/44.1) vs FLAC 270-400MB/hora. Puro costo sin beneficio.
- FLAC permite: transcodificar a Opus/MP3/AAC sin pérdida generacional, validar corrupción, etiquetar una vez (MusicBrainz Picard/Beets, Album Artist + COMPILATION para Navidrome), archivar logs EAC/XLD si ripeás.
- 24-bit no suena mejor en playback (ABX ~53% = azar, Ethan Winer / PMAMagazine). Solo compra headroom de edición. THD propio del Castor (>0.5% lower-treble, ASR) está por encima del ruido de 16-bit.
- Regla: si el master es malo (DR3-5 loudness war), FLAC solo archiva el defecto. El master manda, el formato archiva.

## Consecuencias

- Lidarr/Picard/Beets escriben solo FLAC. Navidrome transcodea a Opus.
- No se aceptan torrents solo-WAV si existe edición FLAC equivalente.
- Revisitar si aparece master DXD/DSD nativo (no transcodeado).

Refs: hydrogenaudio Opus transparency, ITU-R BS.1116-3 Deezer 2026 (160kbps indistinguible), Spek para detectar falsos FLAC, `odd/tasks/arr-stack-first-deployment.md:70-71` pipeline.
