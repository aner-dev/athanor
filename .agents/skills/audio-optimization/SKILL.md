---
name: audio-optimization
description: "Trigger: optimizar audiolibro, comprimir audio ABS, Opus 40k, one-pass audiobook. Optimizes ABS-bound audiobooks with backup, guard and API read-back."
license: Apache-2.0
---

## Activation Contract

Use for every ABS-bound audiobook before item creation/scan and any live replacement. Skip video/Jellyfin output and encoder research.

## Hard Rules

- Read `docs/conventions/audio-optimization.md` for all values; never copy or invent them.
- Use installed `ffmpeg`/`libopus`: no dependency, UI click, provider or secret path.
- `ABS_API_KEY` stays in env only — never argv, logs, chat, manifests or git.
- No live overwrite without verified backup and explicit user authorization for that step.
- Prove success by API read-back (duration, size, codec, cover, authors, collection), never item count.

## Decision Gates

| Condition | Route |
| --- | --- |
| WebM source | `opus40` with `--source`; `one_pass: true` |
| MP3 only | Encode; `one_pass: false` |
| ABX fails at 40k / intro music | Step to `opus48` |
| Device refuses Opus | `aac64`, then `mp364` |
| No backup, credential or guard | STOP |

## Execution Steps

1. Probe and dry-run `scripts/abs-audio-optimize.py` (`--dry-run`): bytes, duration, `one_pass`, sha256.
2. Get authorization; convert with `--backup-dir`. Fail closed on truncation or no saving.
3. Dry-run then apply `scripts/abs-audio-apply.py` (`--item <spec>=<audio>`): backup → delete → upload → scan → read-back → metadata → collection. Empty DELETE bodies are not proof.
4. Verify the new item by API and keep the backup until device playback is confirmed.

## Output Contract

Return preset, `one_pass`, bytes, drift, sha256s, backup, item ids, read-back verdict and rollback path. Name any stopped gate.

## References

- `docs/conventions/audio-optimization.md` — normative values.
- `docs/guides/spoken-library-audio-optimization.md` — commands and rollback.
