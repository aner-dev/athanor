# Podcast transcript → vault note (local lane)

Offline, repo-only lane for `feat/podcast-knowledge-ingest` T3 (ODD S2–S4).
No ABS patch, no live ABS call, no ABS token, and no vault write happens inside
the transcription step.

## Usage

```sh
mise run podcast:transcribe config/spoken-library/titles/<show>/title.json \
  /path/to/episode.mp3 /path/to/transcript.md [--out-vtt /path/to/episode.vtt]
python3 scripts/podcast-vault-note.py --transcript /path/to/transcript.md \
  --spec config/spoken-library/titles/<show>/title.json --out-dir <authorized-dir>
# inspect the printed note, then repeat with --apply to create exactly one file
```

`--model` accepts `base` (default, pilot verdict) or `small` (opt-in, ~2.8×
CPU). `--whisper-module` injects an alternate `WhisperModel` module for tests.
Language comes **only** from `metadata.language` in the spec (`es` or `en`); an
unsupported language or unknown model exits nonzero with a clear stderr and
writes nothing.

## P3/P4 boundary

The transcript is a raw capture (`status: draft-raw`, `dedup: gap`) and the note
is a P3/P4 *stub*: Spanish-language scaffolding, timestamped transcript,
source provenance, and a `# verificacion` block. Checked `[x]` lines name the
transcript/spec actually used. `[!]` lines mark P3 analysis, P4 reception, the
curated summary, and any missing source as pending human work. No critique,
rating, or unverified claim is authored by the script.

## WebVTT caveat

ABS 2.38 can see and serve a `.vtt` as a raw file, but it has no transcript UI
or transcript API. `--out-vtt` is an optional derivative of the Markdown
transcript, never a reason to patch ABS core. Keep the `.md` as the source of
truth for the vault note.

## Vault-path authorization

Scripts never hardcode a vault root. `--out-dir` is supplied by the human for
each authorized run; the default vault-note mode is check/dry-run and only
`--apply` creates a new file. Existing notes are never overwritten. Running
tests or generating a transcript must never write into the live vault — use a
system temp directory for fixtures and outputs.
