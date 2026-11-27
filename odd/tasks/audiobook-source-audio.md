# ODD: audiobook-source-audio — preserve YouTube source audio quality

Status: Active (Date: 2026-11-22)
Branch `feat/audiobook-source-audio` (worktree `homelab.feat-audiobook-source-audio`)
Lane: L2-L3 local for code/tests; live ABS replacement is operator-authorized below
Base: forgejo/main f4f5fe66d70f48077b7d4e22dca41e64717aa395
TDD: on (offline tests for source-copy selection and guarded replacement)
Risk: item 1 (irreplaceable library), item 2 (destructive ABS replacement), item 3 (shared metadata/collection contract); independent verifier required

Header: change the spoken-library default from lossy `opus40` transcoding to **source-copy** for YouTube-sourced audiobooks, based on the operator's listening evidence that opus40 sounds raspy/noisy versus the clean YouTube original. Re-ingest the seven existing AMA items with backup, guarded replacement, metadata reapply and byte/codec read-back.

## Specs

- **S1:** "La verdad que se escucha significativamente peor que el audio original de YouTube No me parece tan clean como se escucha Es algo rasposo y ruidoso Y el de YouTube es muchísimo más clean y satisfactorio"
- **S2:** "subir la calidad del sonido de todos los audiolibros al máximo Ya que no voy a pendorear innecesariamente audiolibros 100 audiolibros de 8 horas Ya que escucharé 5 o menos en simultáneo"
- **S3:** "Así que quizá la optimización de tener el mejor audio posible Aunque ocupe más storage sea Roy"
- **S4:** User selected **Source sin re-encode**: "copiar el audio original de YouTube (AAC/Opus) sin transcode. Cero pérdida generacional; ~1,7 GiB los 7. Requiere confirmar que ABS lo reproduce bien."

## Tasks

- [x] T1 Add source-copy mode to URL ingest and update preset SSOT (S1-S4) Route: inline + tests Commit: this round (scripts/audiobook-url-ingest.py, docs/conventions/audio-optimization.md)
- [x] T2 Verify ABS can play source containers and plan guarded replacement for 7 items (S4) Route: inline + API dry probe Commit: this round (odd/tasks/audiobook-source-audio.md)
- [x] T3 Re-ingest 7 items with backup/delete/upload/scan/metadata/readback (S1-S4) Route: inline + host credential Commit: this round (config/spoken-library/titles/*)
- [ ] T4 Signed commits, PR, CI, independent verifier, merge (S1-S4) Route: inline + gt CLI Commit: pending

## Log

- L1: user verbatim 2026-11-22: "La verdad que se escucha significativamente peor que el audio original de YouTube No me parece tan clean como se escucha Es algo rasposo y ruidoso Y el de YouTube es muchísimo más clean y satisfactorio Así que quizá debemos pagar ese entre comillas sacrificio de un poco más de storage Y subir la calidad del sonido de todos los audiolibros al máximo Ya que no voy a pendorear innecesariamente audiolibros 100 audiolibros de 8 horas Ya que escucharé 5 o menos en simultáneo Y me llevará mucho tiempo y meses Entonces quizá la optimización de tener el mejor audio posible Aunque ocupe más storage sea Roy Ya que no me gusta la current Quality of Sound and Hearing of the Audi Books"
- L2: user selection 2026-11-22: "Source sin re-encode" — copy YouTube source audio bytes with no transcode.
- L3: Evidence. Current seven opus40 outputs sum ~589.9 MiB; retained YouTube sources sum ~1,705 MiB. At 128 kbps, 100×8 h books are ~43 GB, so storage is not the binding constraint. `docs/conventions/audio-optimization.md:24-25` makes opus40 default and requires operator ABX/device evidence for a different preset; L1/L2 are that evidence. Re-encoding an already-lossy YouTube source to opus40 adds a generation; source-copy removes it entirely.
- L4: Constraint. No raw item delete. Replacement must use the repo's guarded applier: backup current audio + manifest, guarded delete, upload source bytes, scan, metadata reapply, exact-title/detail readback, and report codec from `media.audioFiles[0]`. If ABS cannot play a source container, STOP for that item and keep the existing opus40 item.
- L5: Pre-live gates. Dry-run of `abs-audio-apply.py --source-copy` over the seven specs reported native sources and no writes: `La República` 918,135,223 B `.webm`, `El Banquete o del Amor` 142,322,014 B `.webm`, `Timeo` 254,568,279 B `.m4a`, `Cármides` 79,187,348 B `.webm`, `Critón o del deber` 42,303,341 B `.webm`, `Critias o de la Atlántida` 73,430,487 B `.webm`, `De la Brevedad de la Vida` 69,331,680 B `.webm`. Independent verifier found four blockers/warnings; all fixed before live: source mode no longer resumes stale `.opus`, codec readback uses the real source codec, destructive applier requires a manifest sha256 proving untouched native source bytes, ODD T2/table recorded, and the mise wrapper help now advertises source-copy. No live replacement had run at that point.
- L6: First live replacement attempt stopped at the backup guard before any delete: ABS `/api/items/:id/download` returns a ZIP containing the audio, so the measured stream was 146 bytes larger than the inner audio. No ABS mutation occurred, and the backup was kept. Fixed `download_backup()` to unwrap the single-member ZIP, hash/extract the inner audio, and added an offline regression test. Stale backup artifacts from the failed guard were removed; resumed as job-9.
- L7: Guarded replacement completed for all seven items. Each item: backup sha256 verified, hard delete, source upload, scan, two-pass metadata apply (second pass 0 updated), collection fix, and readback. Final ABS state: `Cármides` `7b32dcf3…` opus 79,187,348 B; `Critón o del deber` `c43b1d0e…` opus 42,303,341 B; `Critias o de la Atlántida` `c4710527…` opus 73,430,487 B; `De la Brevedad de la Vida` `8c0b6d58…` opus 69,331,680 B; `El Banquete o del Amor` `7d0bbd3d…` opus 142,322,014 B; `La República` `5c7a24d2…` opus 918,135,223 B; `Timeo` `013fb642…` aac 254,568,279 B. All specs record `source_audio_sha256`. Native WebM audio reports `opus`, native M4A reports `aac`, proving no transcode to the old 40k preset.
