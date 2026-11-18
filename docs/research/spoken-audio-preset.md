# Preset audio-only ytdl-sub (verificado 2026.11.16)

Fuente: paquete instalado `ytdl-sub 2026.11.16` (`prebuilt_presets/music/singles.yaml`,
`helpers/media_quality.yaml`, `plugins/audio_extract.py`) + dry-run real.

## Claves

```yaml
presets:
  jellyfin_audio:
    preset:
      - "Jellyfin TV Show by Date"  # mismo naming sYYYY.eMMDDHH + NFO
    download:
      url: ""
    format: "ba[ext=webm]/ba"      # bestaudio, jamás pide video
    audio_extract:
      codec: "mp3"                  # mp3 = universal (ABS, players, seek barato)
    overrides:
      tv_show_directory: "podcasts" # o "audiobooks"
```

Evidencia dry-run (staging, URL Tao Te King): yt-dlp resuelve
`Downloading 1 format(s): 251` (opus audio-only, cero streams de video) y el
archivo final es `s2017.e122901 - ...mp3` con el naming Jellyfin intacto.

## Por qué mp3 y no opus directo

Opus pesa menos, pero mp3 lo reproduce todo (ABS, Finamp, cualquier player del
host) y el seek es barato. La transcripción (faster-whisper vía ffmpeg) acepta
ambos. Orden de magnitud del ahorro: el Tao en video pesó 961 MB; en audio
ronda los ~100-150 MB (~85-90% menos). Medición exacta en el pilot (T3).

## Regla de route (S1-S2)

`content_type` decide el preset: `podcast|audiolibro → jellyfin_audio`,
`video → jellyfin_youtube`. La clasificación vive en la skill (heurística
yt-dlp + override manual), no en el preset.
