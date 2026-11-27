# URL audiobook ingest — design and operator guide

Status: Active design for `feat/audiobook-url-ingest`.
Entry point: `mise run audiobook:url-ingest <url>... --apply`.
Result: one ABS item per URL in the existing `audiobooks` library, grouped in the `AMA Audiolibros` collection, with opus40 audio and declarative metadata.

## 1. Why a separate command

`audiobook:ingest` moves **host-owned bytes** into the RWO claim. `audiobook:url-ingest` acquires bytes from a URL, validates identity, encodes them, uploads through the ABS API and enriches metadata. High-level both end in an ABS item, but the middle is different: egress, DENY gates, one-pass encoding, API upload and collection membership.

They share ABS library resolution, scan and exact-title read-back. They do not share acquisition. Coupling them would break the host-file contract and existing tests.

## 2. Source contract

Only AMA Audiolibros is trusted. The gate is channel-level, not one hardcoded video:

- channel name must be `AMA Audiolibros`;
- `channel_id`, when present, must be `UCjgHGAoDMD0ERDJctpem1vA`;
- `uploader` must match the channel;
- each title spec identity is `AMA Audiolibros:<video_id>`.

Unknown channels or mismatched ids fail closed before any audio is downloaded. Denied acquisition corpora (See XREF-007 in docs/research/external-research-index.md), retailer catalogs and DENY tokens remain prohibited by `docs/research/free-audiobook-metadata-ssot.md`.

## 3. UX

```bash
# default: read-only source preflight (yt-dlp metadata + discoverer --check), no ABS call
mise run audiobook:url-ingest '<youtube-url>'

# machine-readable plan
mise run audiobook:url-ingest '<url>' --json

# real work
mise run audiobook:url-ingest '<url-1>' '<url-2>' --apply
```

`--apply` is the only write mode. It downloads metadata and audio, encodes to `opus40`, uploads, applies metadata and verifies. There is no implicit destructive replacement of an existing ABS item: an exact-title duplicate stops the run before any write.

## 4. Pipeline

1. `yt-dlp --dump-single-json --skip-download --no-playlist` per URL.
2. Build a title spec under `config/spoken-library/titles/<slug>-<video_id>/` with P0 identity, collection, P1 metadata and cover.
3. `scripts/abs-metadata-discover.py --retrieved-at <today>` validates source identity, DENY tokens, title/author and cover bytes, then fills derived fields and provenance.
4. `yt-dlp -f bestaudio/best` downloads the source audio to `/tmp/audiobook-url-ingest/downloads/<video_id>.<ext>`.
5. Default `--audio-mode source` copies the validated source bytes unchanged (no ffmpeg, no generation loss) and records `source-copy` provenance. Use `--audio-mode encode` for the legacy backed-up `opus40` one-pass encode.
6. `scripts/abs-batch-upload.py` uploads `<video_id><native-suffix>` in source mode or `<video_id>.opus` in encode mode to the existing `audiobooks` library; the spec path is rewritten to match, and ABS creates the destination directory.
7. `scripts/abs-metadata-enrich.py --apply` sets title, authors, narrators, genres, description, cover and collection membership.
8. Final read-back asserts exact title, item id, `media.audioFiles[0]` duration/size/codec, `AMA Audiolibros` collection membership and cover path. Duration drift tolerance is one second or 0.5 %.

## 5. Data ownership

- P0 identity and reviewed P1 metadata live in `config/spoken-library/titles/`.
- P3/P4 stay in the vault; this command never writes them.
- ABS is the library cache and reader. No Kubernetes manifest changes.
- No library is created. `AMA Audiolibros` is a collection inside `audiobooks`, as decided in `odd/tasks/abs-youtube-ama.md:43`.
- The existing collection id is reused; membership is additive.

## 6. Credentials and egress

`ABS_API_KEY` comes from OpenBao `secret/host/agent/abs` (`abs_api_key`) into the one process environment. It is never in argv, stdout, stderr, JSON output or a spec.

Transient downloads, backups and metadata dumps default to `/tmp/audiobook-url-ingest`. Set `AUDIOBOOK_URL_WORK` to a directory on a larger filesystem when encoding long books; the runner creates it if absent. Existing `<video_id>.opus` files are reused on retry.

yt-dlp runs on the host plane with direct egress. This is not the gluetun/VPN torrent lane; do not reuse this command for SoulSeek acquisition. The download is transient; the retained deliverable is the encoded audio in ABS and the declarative spec in the repo.

## 7. Failure ownership

| Failure | Behavior |
|---|---|
| unknown channel / id mismatch | exit 1 before download |
| exact-title duplicate in ABS | exit 1 before spec write or download |
| download, ffmpeg or decode failure | exit 1; original source and backup remain in `/tmp` |
| upload failure | exit 1; no metadata apply |
| metadata apply failure | exit 1; ABS item remains, report item id for repair |
| final read-back failure | exit 1; item is not claimed ready |

Nothing is silently deleted, re-encoded twice or retried without a new explicit apply.

## 8. Testability

Offline tests inject subprocess runner, ABS client and cover fetch. They assert:

- dry-run performs metadata dump + `discoverer --check` but no download, encode, upload or ABS call;
- apply orders dump → discover → download/encode → upload → metadata → read-back;
- duplicate title fails before any write;
- `.opus` suffix from the spec reaches the uploader filename;
- new AMA video ids are accepted while unknown channels and mismatched channel ids are rejected.

No test contacts YouTube or ABS. The live apply for the seven supplied URLs is recorded in `odd/tasks/audiobook-url-ingest.md`.
