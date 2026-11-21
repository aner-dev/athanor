# One-pass Opus 40k for the four AMA audiobooks
Status: Closed
Lane: feat/abs-audio-onepass40

## Specs

**S1** — "03.40.wav se escuchaba bien, es la que mas espacio cuesta?"

**S2** — "Podemos quizá mejorar esa opus. Compression. Levemente. Y cuánto representaría una mejora como al siguiente nivel de compactación. Un poquito más de espacio pero mejor calidad. Quiero saber eso."

**S3** — Operator selection: "40k en los cuatro" (apply one-pass Opus 40 kbps mono to all four AMA Audiolibros items, not just the pilot).

**S4** — Measured in the previous lane: YouTube source for `NJ0FkMyv1fw` is Opus stereo ~127 kbps, 58,912,824 bytes / 3714.98 s. One-pass encodes from that source: 32k = 15,355,638 B (26.1 %), 40k = 19,065,988 B (32.4 %), 48k = 22,779,368 B (38.7 %), 64k = 30,023,162 B (51.0 %). Projected four-book total at 40k: 0,342 GiB (68 % saving vs 1,056 GiB original). The current pilot is second-generation (`one_pass: false`: MP3 → Opus), which explains the operator hearing the YouTube source as cleaner.

**S5** — Non-negotiables inherited from `docs/conventions/audio-optimization.md`: backup before overwrite, fail-closed duration/size checks, no token in logs, ABS API only, verify by item read-back (duration/size/cover/metadata/collection), never rely on item count alone.

## Tasks

- **T1** (S1-S4): add `opus40` preset to the harness and promote it to the declared preset, with offline tests. Commit: pending.
- **T2** (S2-S4): re-download the four YouTube WebM sources and convert one-pass 40k with backup and local decode/duration verification. Commit: `3ae44967b`.
- **T3** (S3-S5): replace the four ABS items by API (guard → hard delete → upload → scan), reapply metadata and verify duration/size/cover/authors/collection. Commit: `392581b27` (+ `56fb76691`).
- **T4** (S3-S5): update the four title specs with new item ids, paths and one-pass provenance. Commit: `392581b27` (+ `56fb76691`).
- **T5** (S1-S5): final checks (`unittest discover`, doc links, diff, base integrity), tracker close and PR. Commit: `34d50dcad`.

## Log

**L1** (user, verbatim): "Estoy comparando la con la versión de YouTube y se siente una pequeña diferencia. Debo aceptar que objetivamente la de YouTube me suena un poquito más clean y como menos. Al oído. Entonces... Podemos quizá mejorar esa opus. Compression. Levemente. Y cuánto representaría una mejora como al siguiente nivel de compactación. Un poquito más de espacio pero mejor calidad. Quiero saber eso."

**L2** (user, verbatim): "03.40.wav se escuchaba bien, es la que mas espacio cuesta?"

**L3** (user, selection): "40k en los cuatro".

**L4** (2026-11-20): lane opened from `forgejo/main` `defda7197`; previous lane `feat/abs-audio-optimization` was merged (#768) and remains untouched. Source WebM for `NJ0FkMyv1fw` already staged at `/tmp/abs-source/NJ0FkMyv1fw.webm`; the other three need download.

**L5** (2026-11-20, T1): test-first observed RED (missing `opus40` key and default `opus32`), then added the preset and promoted it to CLI default in `scripts/abs-audio-optimize.py`. `docs/conventions/audio-optimization.md` now declares `opus40` as the default and keeps `opus32` as the lighter option. `python3 -m unittest tests/scripts/test_abs_audio_optimize.py` → 12 tests OK; full suite → 360 tests OK; `git diff --check` clean.

**L6** (2026-11-20, T2 incident): the first background download of the three remaining WebM sources failed with `ERROR: unable to write data: [Errno 28] No space left on device` after the Steiner source reached 40 % of 354,62 MiB. Diagnosis: `/tmp` was at 99 % (4,9 GiB filesystem, 55 MiB free). Recovery: removed only scratch created by this session (`abs-youtube-ama-review.*`, `abs-youtube-ama-lane.*`, `absaudio-verify.*`, the partial `_r9d4Mq0keE.webm.part`, a duplicate MP3 backup and unused Opus bitrate candidates), freeing ~440 MiB. The three sources are now converted **in one pass via pipe** (`yt-dlp -o - | ffmpeg -i pipe:0 ... opus40`) so the large WebM is never stored; the already-staged `NJ0FkMyv1fw.webm` was encoded locally. No backup of current ABS audio was deleted: the four current files remain under `/tmp/ama-abs-download/` until each replacement is verified.

**L7** (2026-11-20, T2-T4): four WebM sources were converted one-pass to Opus 40k mono VBR (`-b:a 40k -vbr on -ac 1 -compression_level 10`). Durations matched the originals within 0,01 s: 26922.371313 / 3714.967063 / 7665.215396 / 32544.293854 s. A first orchestrator run hit a JSON parser error on ABS's empty DELETE response after the Steiner item was already hard-deleted; the script was corrected to tolerate empty bodies and an already-absent item, then re-run without losing any backup. Final API read-back: all four items are `codec: opus` with sizes 136086852 / 19065988 / 39758266 / 166346507 bytes, cover present, correct authors/narrators, and collection `AMA Audiolibros` holds exactly the four new ids (`c66e2478-f883-4a47-913b-97185203ed92`, `2a71ee86-d43c-4115-8d73-a9839d1f8ea9`, `cf60082f-ed97-4bf3-8e5c-5536065326fe`, `b5391df5-d221-4183-91f7-1f7b903a91b8`). Every applier second pass reported `0 updated`. Full suite 360 tests OK; four per-title `--check` validations OK; `git diff --check` clean. Storage: AMA set 1,056 → 0,336 GiB (−68,1 %), whole library 1,150 → 0,430 GiB. Backups of the pre-change audio remain in `/tmp/ama-abs-download/`; each spec now records `one_pass: true` provenance.

**L8** (2026-11-20, T5): final checks before alignment — `python3 -m unittest discover -s tests/scripts` → 360 tests OK; four per-title `--check` validations OK; `scripts/check-doc-links.sh --list` → 0 findings; `git diff --check` clean; all commits `G` with matching `Signed-off-by`. Base integrity PASS with 0 tree drift; base advanced 8 commits, so this private branch is rebased before the PR.

**L9** (2026-11-20, fresh review): `gentle-ai-verify` returned **CONDITIONAL GO** with no functional blocker. It found stale tracker commit ids from the rebase (corrected above to `f7686effe`, `877ba099e`, `3ae44967b`, `392581b27`, `56fb76691`) and noted the mandatory testing gates. Rerun after alignment: `mise run testing:contract` → **INCOMPLETE** (5 cluster probes SKIP, no `CONFORMANCE_CLUSTER` declared — a gap, never a pass); `mise run testing:workload` → **FILLED**, 7 plans PASS, 0 INCOMPLETE (the unrelated T0 skeleton was fixed on the base). Three durable review probes were added in `tests/scripts/test_abs_audio_onepass40_review.py`, pinning the preset/SSOT, the four specs' ids/provenance/bytes and the tracker evidence. Full suite 363 tests OK; doc links 0 findings; `git diff --check` clean.
