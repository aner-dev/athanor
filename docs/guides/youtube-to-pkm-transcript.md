# YouTube → transcript → PKM Markdown (local-first lane)

Companion guide for `feat/youtube-to-pkm-transcript` (ODD:
`odd/tasks/youtube-to-pkm-transcript.md`). One YouTube URL becomes exactly one
raw P3/P4 Markdown note in the vault. No Audiobookshelf item, scan or library
is touched, and no text→audio/TTS synthesis exists in this lane.

## Usage

```sh
# Socket-free validation; no executable is spawned and no audio is fetched.
mise run youtube:transcribe --check --url '<youtube-url>' \
  --out-dir '<authorized-dir>' --cache-dir '<cache-dir>'

# Same preview contract, different mode label.
mise run youtube:transcribe --dry-run --url '<youtube-url>' \
  --out-dir '<authorized-dir>' --cache-dir '<cache-dir>' --language es

# Apply: metadata + audio-only download, local transcription, one new note.
mise run youtube:transcribe --apply --url '<youtube-url>' \
  --out-dir '<authorized-dir>' --cache-dir '<cache-dir>'

# Apply only a bounded window. --section and --max-seconds are mutually exclusive.
mise run youtube:transcribe --apply --url '<youtube-url>' \
  --out-dir '<authorized-dir>' --cache-dir '<cache-dir>' \
  --section 0:00-3:00

# Same first-three-minutes window as --section 0:00-3:00.
mise run youtube:transcribe --apply --url '<youtube-url>' \
  --out-dir '<authorized-dir>' --cache-dir '<cache-dir>' \
  --max-seconds 180
```

`--language` accepts `auto` (default), `es` or `en`. In previews the value is
echoed literally; at apply time `auto` uses the `language` hint from the
downloader metadata when it is `es|en`, otherwise it falls back to `es`
because the existing transcript/note scripts require an explicit `es|en` in
the title spec. Accepted URL forms are `youtube.com/watch?v=`, `youtu.be/`,
`/shorts/`, `/live/` and `/embed/` with an 11-character video id; playlists
and other hosts are rejected. Both directories must already exist.

`--section START-END` bounds the audio downloaded at apply time. It accepts
`0:00-3:00` (`M:SS`), `00:00:03:00` (the colon-separated spelling of
`00:00-03:00`), `180-360` (plain seconds), and `H:MM:SS` on either side of a
`-`. Values are validated fail-closed (no blanks, no negative or fractional
parts, minute/second fields below 60, end greater than start) and normalized to
integer seconds before yt-dlp receives `--download-sections '*<start>-<end>'`.
`--max-seconds N` requires a positive integer and is shorthand for
`--section 0-N`; the two options cannot be combined. Metadata is still fetched
as full `--dump-single-json`, and `--check`/`--dry-run` remain socket-free with
the same preview JSON even when a section option is supplied.

The apply run prints one compact JSON summary on stdout:
`{"audio":..., "language":..., "note":..., "status":"applied", "transcript":..., "video_id":...}`.
Errors go to stderr with exit 2 for input/executable validation, 1 for
runtime failures and 4 when the target note already exists.

## Local-first rationale

`--apply` calls `yt-dlp` for full metadata and for an audio-only native
download into the operator's `--cache-dir`. There is no
`--extract-audio`/`--audio-format opus` pass: re-encoding a long video burns CPU
and wall time and discards an already-decodable source. The download uses
`bestaudio/best` with output template `<video_id>.%(ext)s`, so yt-dlp keeps its
native container (typically `.webm` or `.m4a`). The script then discovers the
actual file by globbing `<video_id>.*` in the cache, excluding `.md`, `.json`,
`.jsonl` and `.log`, and fails closed when it finds zero or multiple audio
candidates. When `--section`/`--max-seconds` is set, the only extra download
flag is `--download-sections '*<start>-<end>'`; the metadata call stays full
JSON. The native file goes straight to `scripts/podcast-transcribe.py`:
faster-whisper decodes `.webm`/`.m4a` directly, so no conversion is needed. It
writes an ephemeral title spec in a system temp directory, delegates speech-to-text to the existing
`scripts/podcast-transcribe.py` (faster-whisper, CPU int8), then delegates the
new-file-only note write to `scripts/podcast-vault-note.py --apply`. Neither
existing script is modified by this lane, and the wrapper is a pass-through
with no credential or vault path baked in.

OpenRouter STT, OpenCode Go as an STT backend, any API-key option, paid API
call and credential read are out of scope. A future paid-STT lane needs an
explicit policy/ZDR/cost guard before it is allowed.

## Vault authorization and dedup

The vault root authorization is inherited from the human's earlier explicit
choice `/home/aner/pkm`; new notes belong only under
`001 - captura/spoken-library/videos/`. Scripts do not hardcode that root:
the operator supplies `--out-dir` for every run, and previews plus tests use
system temp directories only. Existing notes are never overwritten. The note
filename and identity are keyed by the YouTube `video_id`, so the same video
cannot produce a second note while two different videos with the same title
do not collide.

## Cache and no-delete policy

Downloaded audio stays in `--cache-dir` under `<video_id>.<native-ext>` (for
example `<video_id>.webm` or `<video_id>.m4a`) and the transcript stays beside
it (`<video_id>.md`). The lane never auto-deletes cached audio, including after
a failed note write, a dedup refusal or an ambiguous extension. A stale
`.opus` from an earlier run is left untouched: if two audio candidates exist,
the run stops with exit 1 and lists both, so cleanup stays a human decision.
The only transient artifact is the title spec, removed by its system-temp
directory when the apply run ends.

## Test surface

`tests/scripts/test_youtube_to_pkm_transcript.py` uses fake downloader,
transcriber and note-writer executables in a fresh system temp directory. It
pins exact stdout/stderr, call order, URL/video_id parsing, language handling,
socket-free previews, no-overwrite and cache non-deletion. It also covers
section parsing/validation, `--download-sections` flags for `--section` and
`--max-seconds`, native `bestaudio/best` flags with no re-encode, actual-file
discovery for `.webm` and `.m4a`, sidecar exclusion, multiple-candidate failure
and unchanged previews when a section option is present. No test downloads
audio, uses a socket or touches the live vault.
