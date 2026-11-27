---
name: flac-verification
description: >
  Trigger: verificar FLAC, fake FLAC, transcode, upscale, MD5, flac -t,
  flaccheck, quality gate pre-import, autenticidad lossless.
  Post-complete / pre-import gate para arr-stack. Sin MATERIAL secreto.
license: Apache-2.0
---

# FLAC Verification

Scope: homelab repo + workstation. Gate de autenticidad sobre `complete/` antes que Lidarr importe. No mueve, no borra, no escribe tags salvo ReplayGain en lane writer.

## Invariants (heredadas, no redecidir)

- FLAC-only (ADR-116). Solo Lidarr mueve/renombra. `Write Tags: Never` si Beets es writer.
- Navidrome RO + `PurgeMissing: never`. Kill-switch intacto. Secretos por nombre, nunca valor.
- Veredicto sin firma = evidencia, no prueba. `GENUINE` ≠ procedencia (eso es AccurateRip/CTDB).

## Procedimiento (barato → caro)

1. `flac -t FILE` — integridad + MD5 interno. Barato, todo el álbum. Exit ≠ 0 = corrupto.
2. `metaflac --show-md5sum FILE` — registra expected MD5. `000...` = sin MD5 embebido, reportar.
3. `flaccheck scan DIR --format json --quiet --workers N -o out.json` — filtra `results[]` por `transcode_verdict` en {TRANSCODED, SUSPICIOUS}. `skipped`/`errors` no vacío = revisar. Sin `--fail-on`: el gate es parsear JSON con `jq`.
4. Spek o `flaccheck --mode max --explain` SOLO sobre SUSPICIOUS/INCONCLUSIVE — muestreo manual. Muro abrupto + negro arriba = corte códec. Desvanecido gradual = master viejo.
5. `rsgain easy DIR` — ReplayGain album (rsgain 3.8 easy mode, recursivo por álbum). ÚNICO paso que escribe tags → solo en lane del writer (Beets/Picard), nunca en paralelo. Verificado 2026-11-11: escribe REPLAYGAIN_ALBUM/TRACK_GAIN+PEAK.
6. `dr14_tmeter -f FILE` (pipx dr14-t-meter 2.2.0) — REPORT-ONLY. DR no comparable con TT-DR, jamás gate.

## Enganche

Post-complete / pre-import (sobre `complete/`, antes que Lidarr importe). `media/` es zona Retain y Lidarr trackea path absoluto: revertir post-import = huérfana en `lidarr.db`.

## NO hacer

- No borrar/mover por veredicto (máx. reportar + rechazar release antes del import).
- No reinventar FFT/thresholds. No correr ReplayGain en paralelo al writer.
- No tocar secrets/OpenBao. No fijar rutas `/data` hasta cerrar L6 ítem (2) de qbittorrent-server.
- Material band-limited (vinilo, clásica vieja, seno test) da INCONCLUSIVE: no borrar, confirmar con `showspectrumpic`.

## Evidencia

- Test 2026-11-11: `fake128.flac` → TRANSCODED conf 0.73, cutoff 16500Hz, guess MP3 128. `genuine.flac` seno 440Hz → INCONCLUSIVE conf 0.10 (abstención honesta, sin HF que analizar). `flac -t` PASS ambos (integridad ≠ autenticidad).
- Binario: `~/.local/share/cargo/bin/flaccheck` v0.1.2 (cargo install --path crates/flaccheck-cli, no publicado en crates.io).
