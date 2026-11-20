# Audiobook audio optimization — convention

**Status:** normative for the homelab spoken library. Evidence:
[`docs/research/abs-audio-optimization-engine.md`](../research/abs-audio-optimization-engine.md).
**Owner:** this file owns the preset values. `spoken-library` and `youtube-vendor`
only point here; `docs/research/spoken-audio-preset.md` stays evidence for the
ingest preset, not a second SSOT.

## Decision

The encoder is `ffmpeg`/`libopus`; do not add a PyPI/Docker dependency for a
wrapper. The homelab adds only a thin policy layer: ABX gate, backup, atomic
replace, ABS scan and API read-back. `scripts/abs-audio-optimize.py` is that layer.

## Presets (SSOT)

| Preset | ffmpeg args | Container | Use |
| --- | --- | --- | --- |
| `opus40` (default) | `-c:a libopus -b:a 40k -vbr on -ac 1 -compression_level 10` | `.opus` | Operator-selected after listening to one-pass samples. ~68 % size reduction projected for the four AMA books; removes the MP3 generation when used with `--source`. |
| `opus32` | `-c:a libopus -b:a 32k -vbr on -ac 1 -compression_level 10` | `.opus` | Lighter option (~74 % saving). Valid, but the operator preferred 40k on the same content. |
| `opus48` | same with `-b:a 48k` | `.opus` | Operator opts up after ABX, or intro music matters. |
| `opus24` | same with `-b:a 24k` | `.opus` | Maximum compression; ABX gate mandatory, not a default. |
| `aac64` (fallback) | `-c:a aac -b:a 64k -ac 1` | `.m4a` | Device refuses Opus. FFmpeg guide: 64 kbps/channel for transparency. |
| `mp364` (last resort) | `-c:a libmp3lame -b:a 64k -ac 1` | `.mp3` | Keeps the original extension and therefore the ABS `item_id`; use only when Opus playback fails. |

**Forbidden:** xHE-AAC (ABS FAQ: unsupported by FFmpeg ≤ 7), stereo at speech
bitrates unless explicitly requested, and silent re-encode of an already
lossy file without recording the generation in the manifest.

## One-pass rule

Prefer re-downloading the YouTube source by `videoId` and encoding **once** to
the target. If only the existing MP3 is available, the manifest must record
`"one_pass": false` so the second generation is visible to review. The harness
accepts `--source <original>` for the one-pass path.

## Procedure (no exceptions)

1. `scripts/abs-audio-optimize.py --input FILE --preset PRESET --backup-dir DIR --dry-run`.
2. ABX the candidate against the original on a speech sample and an intro sample
   ([protocol](../research/abs-audio-optimization-engine.md)). Operator decides.
3. Apply with the same arguments (no `--dry-run`); the harness backs up first,
   encodes to staging, checks duration (≤ 1 s or 0.5 % drift) and that size
   shrank, then `os.replace`s the result and writes a sha256 manifest.
4. Trigger `POST /api/libraries/<id>/scan` and read back
   `GET /api/items/<id>`: duration, size and cover must match the manifest.
   Item count alone is NOT proof (the Wen-tzu truncation incident).
5. Keep the backup until the operator confirms playback on the real device.

## Invariants

- No overwrite without a verified backup; fail closed on truncation, no-saving
  or ffmpeg error, leaving the original untouched.
- `ABS_API_KEY` travels in the process environment only; never argv, logs,
  commits or manifests.
- No ABS UI clicks; libraries/items/collections are addressed by API.
- Live media replacement is a destructive operation and needs explicit human
  authorization for that step, separate from the research/implementation lane.

## References

- Research and measured candidates: `docs/research/abs-audio-optimization-engine.md`.
- Harness: `scripts/abs-audio-optimize.py`; offline probes:
  `tests/scripts/test_abs_audio_optimize.py`.
- ABS FAQ: MP3 universal but "outstanding issues with seeking within very long
  mp3 files"; Opus "comparable quality at much lower bitrates"; iOS Opus supported.
