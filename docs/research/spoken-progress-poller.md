# Poller de progreso: listening-log como hechos

## Mecanismo por fuente (verificado)

- **Audiobookshelf**: el objeto user (`/api/authorize`, Bearer token) trae
  `mediaProgress[]`: `libraryItemId`, `episodeId`, `duration`, `progress`
  (0-1), `currentTime`, `isFinished`, `lastUpdate`, `startedAt`. Fuente:
  `api.audiobookshelf.org` (sección Login, objeto user). El poller hace diff
  contra el poll anterior y apendea hechos nuevos.
- **Jellyfin**: webhooks por "ticks" de playback — impredecible en tracks
  largos (fuente: coryd.dev, 2025). Preferir poll de sesiones/items en
  progreso si la API lo expone; webhook como fallback ruidoso, no como fuente.
- **Navidrome**: sin webhooks; opciones: scrobble a ListenBrainz
  (self-hosted via `ListenBrainz.BaseURL`, ej. Maloja), poll del endpoint
  privado "Recently Played", o plugin WASM propio (soporte 2026, fuente:
  coryd.dev 2026-02). Decisión por fuente en fase 2.

## Forma del hecho (vault)

Append-only, un `listening-log` diario en el inbox o nota dedicada:

```markdown
- 2026-11-18 21:14 | audiobookshelf | <show> s2017.e122901 | 33% (1980/6002s) | episodeId ep_...
```

El agente enriquece a demanda (qué obra es, qué % nuevo desde ayer); el poller
nunca interpreta, solo registra. Sin preguntas, sin juicios.

## Credencial

Token de usuario ABS (Bearer). Vive en el host-plane como el resto
(OpenBao → una sola variable en el proceso del poller). Nunca en el repo.
