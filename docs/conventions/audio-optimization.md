# Audiobook audio optimization — standard

**Status:** normative for the homelab spoken library. Scope: **every new
AMA/audiolibro audiobook downloaded into Audiobookshelf (ABS)** — whether it
arrives through `spoken-library`, through an audio-only `youtube-vendor` output
or through a host-plane download — and every later live media replacement of
those items. The optimization gate runs **before** the ABS item is created or
scanned.
**Preset SSOT:** this file owns preset values, thresholds and prohibitions.
The `audio-optimization` and `spoken-library` skills point here; they never
duplicate values. `docs/research/spoken-audio-preset.md` stays evidence for the
ingest preset, not a second SSOT.
**Evidence:** [`docs/research/abs-audio-optimization-engine.md`](../research/abs-audio-optimization-engine.md).

## Decision

The encoder is the already-installed `ffmpeg`/`libopus`; add no PyPI/Docker
wrapper or new encoder dependency. The homelab adds only a thin policy layer:
probe → dry-run → backup → guard → atomic replace → ABS API replacement →
metadata reapplier → API read-back. `scripts/abs-audio-optimize.py` is that
layer for local conversion; `scripts/abs-audio-apply.py` is the productized
live applier (T2 of this lane).

**`source-copy` is the default for YouTube-sourced audiobooks in ABS.** The
operator's 2026-11-22 listening evidence found `opus40` raspy/noisy versus the
clean YouTube original, so quality now outranks storage for this lane. `opus40`
remains a valid storage-constrained preset and requires explicit operator choice
and evidence in the title spec's `provenance[]`; it is never an agent's aesthetic
choice.

## Presets (SSOT)

| Preset | ffmpeg args | Container | Use |
| --- | --- | --- | --- |
| `source-copy` (default for YouTube) | none — copy source audio bytes | native (`.webm`, `.m4a`, `.mp4`) | Best available quality: zero re-encode, zero extra generation loss. Measured seven-item source set ≈ 1,705 MiB vs 590 MiB at `opus40`. Requires ABS playback proof per container. |
| `opus40` | `-c:a libopus -b:a 40k -vbr on -ac 1 -compression_level 10` | `.opus` | Storage-constrained fallback, only on explicit operator choice. Measured on the AMA set: 1,056 → 0,336 GiB (−68,1 %). |
| `opus32` | `-c:a libopus -b:a 32k -vbr on -ac 1 -compression_level 10` | `.opus` | Lighter option (~74 % saving on second-generation MP3 input). Valid, but the operator preferred 40k on the same content. |
| `opus48` | same with `-b:a 48k` | `.opus` | Operator opts up after ABX, or intro music matters. |
| `opus24` | same with `-b:a 24k` | `.opus` | Maximum compression; ABX gate mandatory, not a default. |
| `aac64` (fallback) | `-c:a aac -b:a 64k -ac 1` | `.m4a` | Device refuses Opus. FFmpeg guide: 64 kbps/channel for transparency. |
| `mp364` (last resort) | `-c:a libmp3lame -b:a 64k -ac 1` | `.mp3` | Keeps the original extension and therefore the ABS `item_id`; use only when Opus playback fails. ABS has known seeking issues in very long MP3 files. |

**Forbidden:** xHE-AAC (ABS FAQ: unsupported by FFmpeg ≤ 7), stereo at speech
bitrates unless explicitly requested, and silent re-encode of an already
lossy file without recording the generation in the manifest and title spec.

## Decision tree

| Situation | Route |
| --- | --- |
| YouTube WebM/Opus source is available or retrievable by `videoId` | **Copy the source bytes** to ABS (`source-copy`); record `one_pass: false` and the source sha256. If the operator explicitly chooses storage savings, encode to `opus40` from `--source` with `one_pass: true`. Use `AUDIOBOOK_URL_WORK` on a large filesystem; never start a known-disk-full conversion. |
| Only the current MP3/lossy file is available | Encode from that file, record `one_pass: false` so the second generation is visible to review. No silent re-encode. |
| ABX shows speech is clean but intro music is degraded | Step to `opus48`; document the operator's reason. |
| ABX still shows speech degradation at 48k, or the device cannot direct-play Opus | Step to `aac64` (mono). |
| AAC also fails, or preserving the ABS `item_id`/extension is mandatory | `mp364`, last resort; accept the long-MP3 seek caveat. |
| Output is not smaller, duration drifts, or ffprobe/ffmpeg is ambiguous | STOP: fail closed, original untouched. |

## Required evidence

Record these fields in the conversion manifest and in the title spec's
`provenance[]` before claiming success:

- before/after **bytes** (exact integers), plus the measured codec from the
  output probe;
- before/after **duration** and the drift check: `abs(after − before) ≤
  max(1 s, 0.5 % of before)`;
- `one_pass` flag (`true` only when encoding from the original WebM/source);
- **sha256** of the backed-up input and of the output, plus the backup path;
- for the live step: old and new ABS `item_id`, scan requested, and API
  read-back of duration, size, codec, cover, authors/narrators and collection
  membership.

Item count, a `200` from the scan trigger, or a local file existing is **not**
evidence of a correct replacement.

## Procedure (no exceptions)

1. **Probe and dry-run.** Inspect the file, never its name:
   ```bash
   ffprobe -v error -show_entries format=duration,size:stream=channels \
     -of json /tmp/ama-abs-download/NJ0FkMyv1fw.mp3
   python3 scripts/abs-audio-optimize.py \
     --input /tmp/ama-abs-download/NJ0FkMyv1fw.mp3 \
     --source /tmp/abs-source/NJ0FkMyv1fw.webm \
     --preset opus40 --backup-dir /tmp/ama-abs-backup \
     --decode-check --dry-run
   ```
   The plan prints the measured input probe, target path, preset and
   `one_pass`; it writes nothing. Omit `--source` only on the documented MP3
   fallback path.
2. **ABX.** Listen to a speech sample and an intro sample against the original
   using the protocol in the research doc. The operator decides the preset.
3. **Backup and convert.** Repeat the command without `--dry-run`. The harness
   writes a timestamped backup first, encodes into staging, checks duration
   and that size shrank, decodes when `--decode-check` is set, then atomically
   replaces the staged file and writes `<name>.manifest.json` with the
   required evidence.
4. **Guard, then live replacement.** Verify the manifest and the ABS item's
   old size/codec before deleting anything. Only then, with explicit human
   authorization, run `scripts/abs-audio-apply.py --item <spec>=<audio>
   --backup-dir <dir> --dry-run` and then the same command with `--apply`.
   The applier guards the current size, backs up the live bytes, hard-deletes,
   uploads, scans, polls the new item by exact title, verifies codec/size/
   duration, updates the spec, reapplies metadata twice (second pass `0
   updated`) and repairs collection membership. Empty/non-JSON DELETE and scan
   bodies are tolerated as responses, never parsed as success; proof is the
   new-item read-back. If the old item already vanished before the run, STOP
   and re-resolve the id from API evidence instead of retrying blindly.
5. **Reapply metadata.** The applier owns the `--check` → `--dry-run` →
   `--apply` sequence via `scripts/abs-metadata-enrich.py` so cover, authors/
   narrators and collection membership survive the new item id. If a manual
   reappliance is needed, run those modes directly and require `0 updated` on
   the second pass.
6. **Read back and retain.** `GET /api/items/<new_id>` and the collection GET
   must match the manifest and the spec: codec, duration, size, cover, authors
   and collection membership. Item count or a scan response is still not
   proof. Keep the backup until playback on the real device is confirmed.

## Rollback

- Before the live swap: a failing guard leaves the original file untouched;
  keep the backup and record the failure in the title spec. Do not retry with a
  different preset without a new dry-run.
- After a bad read-back: re-run the guarded replacement against the backup,
  reapply metadata and read back again. Never delete the backup because a
  local conversion "succeeded".
- For an already-truncated item (Wen-tzu incident), hard-delete the defective
  item by API, upload the complete backup, request a scan and prove full
  duration and size **before** reapplying metadata.

## Failure modes

| Failure | Response |
| --- | --- |
| Disk full during WebM staging or encoding | Stop before conversion; free scratch outside the worktree or encode from a pipe. Never delete a backup to make room. |
| Empty/non-JSON DELETE response | Do not parse it as success; let the applier upload/scan and prove the new item by read-back. An old item missing before the run is a guard failure — STOP. |
| Truncation / short duration / no size saving | Fail closed, remove only the staging file, original untouched; never upload the candidate. |
| ffmpeg error, decode-check failure, ambiguous ffprobe | Same fail-closed path; keep the backup and report the stderr summary without secrets. |
| Missing `ABS_API_KEY`, ambiguous library/item match | STOP; no live operation. Use the host-plane credential flow, environment only. |

## Hard prohibitions

- No xHE-AAC, no new encoder dependency, no UI clicks in ABS.
- No overwrite without a verified backup and explicit authorization for the
  live replacement; no backup deletion until device playback is confirmed.
- No `ABS_API_KEY` in argv, logs, chat, manifests or git; legacy `ABS_TOKEN`
  stays an environment-only alias.
- No success claim from item count alone, and no new provider or secret path.
- No preset values copied into skills — this file is the SSOT.

## References

- Operating guide: [`docs/guides/spoken-library-audio-optimization.md`](../guides/spoken-library-audio-optimization.md).
- Agent skills: `.agents/skills/audio-optimization/SKILL.md`, `.agents/skills/spoken-library/SKILL.md`.
- Harness, applier and offline tests: `scripts/abs-audio-optimize.py`, `scripts/abs-audio-apply.py`, `tests/scripts/test_abs_audio_optimize.py`, `tests/scripts/test_abs_audio_apply.py`.
- Measured candidates and A/B protocol: `docs/research/abs-audio-optimization-engine.md`.
