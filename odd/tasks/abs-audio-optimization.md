# ABS audio storage optimization
Status: Active
Lane: feat/abs-audio-optimization

## Specs

**S1** — "si armalo, pero quiza ya existe un engine/project en github optimo para esto? o quiza ffmpeg agentic skills & harness integration? ivnestigá eso deeply, quiza estariamos reinventando una solucion que ya esta super optimizada, o NO, eso debe ser respondido por research y documentado!"

**S2** — "Los audiros pesan muchos gigas de espacio. Existe una forma de hacer un una comprensi u optimización en el tema de storage y mantener la misma calidad de audio, ya que quizás que una compresión de audio para bajar muy significativamente el porcentaje del disco que ocupa cada audiolibro se traduzca en una mejora prácticamente imperceptible para mi oído sobre el audiolibro. ¿Qué opinás?"

**S3** — Medición local ya realizada sobre 60 s de habla del Steiner (MP3 128 kbps estéreo, 960.812 bytes/min): MP3 64k mono = 480.620 B (50 %), MP3 96k estéreo = 720.908 B (75 %), AAC-LC 64k mono = 497.818 B (52 %), Opus 48k mono = 365.608 B (38 %), Opus 32k mono = 246.519 B (26 %). Proyección sobre 1,1 GiB: 0,53 / 0,79 / 0,55 / 0,40 / 0,27 GiB respectivamente.

**S4** — Restricciones del repositorio: ABS es API-first, sin UI clicks; credencial host-plane (`ABS_API_KEY` desde `secret/host/agent/abs`); ninguna sobreescritura sin backup; verificación por duración/tamaño y playback, no solo por conteo de ítems (lección del Wen-tzu truncado).

## Tasks

- **T1** (S1): research profundo — motores/projects de GitHub y skills agenticas de ffmpeg; decidir con evidencia entre reutilizar y construir; documentar el veredicto en `docs/research/`. Commit: `54011494f`.
- **T2** (S1-S3): protocolo A/B y preset candidato; medir muestras reales y fijar umbral perceptivo con criterio explícito. Commit: `fa9fe2c1e`.
- **T3** (S1-S4): implementar el harness de conversión reutilizando lo que T1 dictamine; backup, rename atómico, scan y verificación por API; tests offline. Commit: `d1c990d1c` (+ `695e9f0b1`).
- **T4** (S1-S4): SSOT de convención/preset y puntero desde la skill `spoken-library` si aplica; documentación operativa. Commit: pending.
- **T5** (S2-S4): aplicar a los cuatro audiolibros de AMA Audiolibros por API con verificación de duración, tamaño, portada y colección. Commit: pending.
- **T6** (S1-S4): checks finales (tests, `git diff --check`, base integrity), cierre del tracker y PR. Commit: pending.

## Log

**L1** (user, verbatim): "Los audiros pesan muchos gigas de espacio. Existe una forma de hacer un una comprensi u optimización en el tema de storage y mantener la misma calidad de audio, ya que quizás que una compresión de audio para bajar muy significativamente el porcentaje del disco que ocupa cada audiolibro se traduzca en una mejora prácticamente imperceptible para mi oído sobre el audiolibro. ¿Qué opinás?"

**L2** (user, verbatim): "si armalo, pero quiza ya existe un engine/project en github optimo para esto? o quiza ffmpeg agentic skills & harness integration? ivnestigá eso deeply, quiza estariamos reinventando una solucion que ya esta super optimizada, o NO, eso debe ser respondido por research y documentado!"

**L3** (2026-11-20): lane abierta desde `forgejo/main` `343892532`; el branch anterior `feat/abs-youtube-ama` fue mergeado (#763) y retirado. El research decide si se reutiliza una solución existente antes de escribir código.

**L4** (2026-11-20, T1 research): answered the reuse-vs-build question in `docs/research/abs-audio-optimization-engine.md` with an INDEX row. Checked `abopus` (MIT; Opus default 24k mono VBR, skip/copy already-optimal, metadata/cover preservation; tiny project, no ABX, no ABS verification), `ffmpeg-skill` (MIT; probe → prefer lossless → dry-run → verify → keep originals, but no `.opus` in its output mapping and forbids raw ffmpeg), `m4b-tool` and `AudioBookConverter` (packaging/GUI converters, not perceptual optimizers). Codec evidence: RFC 7587 §3.1.1 puts 28-40 kbps in the fullband-speech sweet spot; Google MUSHRA measured 32 kbps at 97.2/100 vs 99.3 original; FFmpeg AAC guide says 64 kbps/channel for transparency. ABS FAQ was verified directly: "MP3 is supported by pretty much everything" but "outstanding issues with seeking within very long mp3 files", Opus gives "comparable quality at much lower bitrates", Apple added iOS Opus support, and xHE-AAC is unsupported by FFmpeg <=7. **Verdict:** do not add an encoder dependency; build a thin homelab policy layer (ABX gate, backup, atomic rename, ABS scan and duration/size/playback readback). Candidate preset: Opus 32 kbps mono VBR, AAC-LC 64 kbps mono fallback; re-encode once from the YouTube source when available to avoid a second lossy generation. No ABS state or media file was changed during research.

**L5** (2026-11-20, T2-T3): A/B protocol and five measured candidates appended to `docs/research/abs-audio-optimization-engine.md`; ephemeral samples live in `/tmp/abs-audio-ab/{speech,intro}` (not committed). `scripts/abs-audio-optimize.py` implements probe → pure plan → dry-run → backup → encode → duration/size check → atomic replace → sha256 manifest, with optional `--verify-abs` reading duration/size through `GET /api/items/:id` and no token in stdout. `tests/scripts/test_abs_audio_optimize.py` covers 7 offline cases (plan purity, one-pass marker, truncation/no-saving fail-closed, dry-run writes nothing, backup before replace, token secrecy). Test-first observed RED (7 errors, missing module) then GREEN. Full suite `python3 -m unittest discover -s tests/scripts` → 355 tests OK; `git diff --check` clean. Real dry-run on `NJ0FkMyv1fw.mp3` planned `/tmp/ama-abs-download/NJ0FkMyv1fw.opus` from a 3714.96 s / 59440556-byte input. Two inherited defects fixed on the way: `dedup: pending` is not accepted by `spoken-pkm-bridge` (now `gap` in two specs) and the bridge integration test expected 1 descriptor when 5 are now declared.

**L6** (2026-11-20, T4): `docs/conventions/audio-optimization.md` owns the preset SSOT (opus32 default; opus48/opus24 opt-in after ABX; aac64/mp364 fallbacks; xHE-AAC forbidden), the one-pass rule and the backup→verify→scan→readback procedure. `.agents/skills/spoken-library/SKILL.md` now points to it as step 6 without duplicating values. `scripts/check-doc-links.sh --list` reported 0 findings after fixing one relative path in the research doc; full suite still 355 tests OK.
