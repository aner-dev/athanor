# Spoken library — audio optimization operating guide

Human runbook for the standard in
[`docs/conventions/audio-optimization.md`](../conventions/audio-optimization.md).
That convention owns every preset value, tolerance and prohibition; this guide
only sequences the commands. Measured evidence:
[`docs/research/abs-audio-optimization-engine.md`](../research/abs-audio-optimization-engine.md).

Scope: **every audiobook downloaded into ABS** (AMA/audiolibro), before the ABS
item is created or scanned, and any later live replacement of that media.
The `audio-optimization` skill gates this flow; `spoken-library` invokes it
mandatorily, and `youtube-vendor` points at it for audio-only ABS-bound output.

## Preflight (do not skip)

1. **Credential.** Materialize `ABS_API_KEY` through the host-plane credential
   flow (`docs/conventions/host-credential-standard.md`); it lives in the
   process environment only — never argv, logs, chat, files or git. Check
   presence without printing the value:
   ```bash
   test -n "${ABS_API_KEY:-}" && echo "credential present"
   curl -fsS -o /dev/null -w 'me=%{http_code}\n' \
     -H "Authorization: Bearer $ABS_API_KEY" \
     https://audiobookshelf.athanor.local/api/me
   ```
   Legacy `ABS_TOKEN` is an environment-only alias, not a new secret path.
2. **Disk space.** Source WebM files are large (one AMA source is ~354 MiB) and
   this workstation's `/tmp` has been seen at 99 % during a download. Check
   free space before staging; use a scratch directory outside the worktree, and
   never delete a backup to make room. If space is tight, download and encode
   through a pipe, keeping the same guard evidence.
3. **Source WebM.** Read the `videoId` from the title spec's `identity.p0`;
   stage `/tmp/abs-source/<videoId>.webm` from the same `provenance[].url` (no
   new provider). If there is no WebM, use the MP3 fallback and record
   `one_pass: false`.
4. **Harness.** `python3 scripts/abs-audio-optimize.py --help` must work;
   `ffmpeg`/`libopus` are already installed. No new encoder dependency.

## One book, end to end

Use the 53 Sutras spec as the concrete example. All paths below are local
scratch, outside the repo.

### 1. Probe and dry-run

```bash
ffprobe -v error -show_entries format=duration,size:stream=channels \
  -of json /tmp/ama-abs-download/NJ0FkMyv1fw.mp3

python3 scripts/abs-audio-optimize.py \
  --input /tmp/ama-abs-download/NJ0FkMyv1fw.mp3 \
  --source /tmp/abs-source/NJ0FkMyv1fw.webm \
  --preset opus40 --backup-dir /tmp/ama-abs-backup \
  --decode-check --dry-run
```

The plan prints the measured input probe, output path, preset and `one_pass`;
it writes nothing. `source-copy` is the default for YouTube-sourced audiobooks:
native source bytes are copied with no re-encode. Use the explicit opus40 path
only for storage-constrained cases with recorded operator evidence. Omit
`--source` only on the documented MP3 fallback path, and mark it accordingly.

### 2. Backup, convert, guard

```bash
python3 scripts/abs-audio-optimize.py \
  --input /tmp/ama-abs-download/NJ0FkMyv1fw.mp3 \
  --source /tmp/abs-source/NJ0FkMyv1fw.webm \
  --preset opus40 --backup-dir /tmp/ama-abs-backup \
  --decode-check | tee /tmp/ama-abs-backup/NJ0FkMyv1fw.apply.json
```

The harness writes a timestamped backup first, encodes to staging, rejects
duration drift beyond `max(1 s, 0.5 %)`, rejects a file that did not shrink,
optionally decodes the result, then atomically replaces the output and writes
`/tmp/ama-abs-backup/NJ0FkMyv1fw.mp3.manifest.json`. That manifest carries the
before/after bytes, duration, `one_pass`, both sha256 values and the backup
path. Read it before touching ABS:

```bash
python3 -c 'import json;m=json.load(open("/tmp/ama-abs-backup/NJ0FkMyv1fw.mp3.manifest.json"));print({k:m[k] for k in ("preset","one_pass","before","after","input_sha256","output_sha256","backup")})'
```

A failure here leaves the original intact; stop and report it.

### 3. Live replacement (authorized step)

Live replacement is destructive: it needs a verified backup and **explicit
user authorization for that step**. `scripts/abs-audio-apply.py` (or
`mise run audiobookshelf:audio-optimize -- ...`) performs guard → backup →
hard delete → upload → scan → read-back → spec update → metadata reapply →
collection repair. Dry-run is read-only and is the default mode:

```bash
python3 scripts/abs-audio-apply.py \
  --item config/spoken-library/titles/53-sutras-de-buda/title.json=/tmp/ama-abs-download/NJ0FkMyv1fw.opus \
  --backup-dir /tmp/ama-abs-backup --dry-run
```

Compare the printed `current_bytes` with the pre-change size in the manifest.
Only with explicit authorization, run the same command with `--apply`:

```bash
python3 scripts/abs-audio-apply.py \
  --item config/spoken-library/titles/53-sutras-de-buda/title.json=/tmp/ama-abs-download/NJ0FkMyv1fw.opus \
  --backup-dir /tmp/ama-abs-backup --apply
```

The applier tolerates empty/non-JSON DELETE and scan bodies (it never parses
them as success), but a missing old item before the run is a guard failure:
STOP and re-resolve the id. It writes the new
`abs_item_id`, `paths` and audio-optimization `provenance[]` into the title
spec; keep that spec change with the lane's work. For a manual metadata pass,
use `scripts/abs-metadata-enrich.py` `--check` → `--dry-run` → `--apply`; the
applier already requires `0 updated` on its second pass.

### 4. Independent API read-back

```bash
NEW_ITEM_ID=$(jq -r '.abs_item_id' config/spoken-library/titles/53-sutras-de-buda/title.json)
curl -fsS -H "Authorization: Bearer $ABS_API_KEY" \
  "https://audiobookshelf.athanor.local/api/items/$NEW_ITEM_ID" \
  | jq '{id, codec:.media.audioFiles[0].codec, duration:.media.audioFiles[0].duration, size:.media.audioFiles[0].metadata.size, coverPath, authors:[.media.metadata.authors[].name], narrators}'
curl -fsS -H "Authorization: Bearer $ABS_API_KEY" \
  https://audiobookshelf.athanor.local/api/collections \
  | jq '.collections[] | select(.name=="AMA Audiolibros") | {name, books:[.books[].id]}'
```

Compare codec `opus`, size and duration against the manifest; cover, authors
and collection membership must match the spec. Keep the backup until playback
on the real device is confirmed.

## Batch (four AMA books)

Stage one WebM per `videoId` first; then dry-run the whole batch and inspect
every plan before any live step:

```bash
for slug in 53-sutras-de-buda como-alcanzar-el-conocimiento-de-los-mundos-superiores hua-hu-ching wen-tzu; do
  spec="config/spoken-library/titles/$slug/title.json"
  vid=$(jq -r '.identity.p0 | split(":")[1]' "$spec")
  echo "== $vid =="
  python3 scripts/abs-audio-optimize.py \
    --input "/tmp/ama-abs-download/$vid.mp3" \
    --source "/tmp/abs-source/$vid.webm" \
    --preset opus40 --backup-dir /tmp/ama-abs-backup \
    --decode-check --dry-run
done
```

Repeat that loop without `--dry-run` only after the operator accepts the
plans. Then dry-run and apply the applier **one item at a time**, reusing the
one-book commands with each spec/audio pair:

```bash
for slug in 53-sutras-de-buda como-alcanzar-el-conocimiento-de-los-mundos-superiores hua-hu-ching wen-tzu; do
  spec="config/spoken-library/titles/$slug/title.json"
  vid=$(jq -r '.identity.p0 | split(":")[1]' "$spec")
  python3 scripts/abs-audio-apply.py \
    --item "$spec=/tmp/ama-abs-download/$vid.opus" \
    --backup-dir /tmp/ama-abs-backup --dry-run
done
```

Replace `--dry-run` with `--apply` only for an authorized batch, and read each
new item back with the section 4 GETs before moving to the next. Never
bulk-delete first; stop the batch at the first failing guard so the remaining
items stay untouched.

## Rollback

- Guard failed or ffmpeg failed: nothing was replaced; keep the backup, report
  the manifest/stderr summary and retry only after a new dry-run.
- Bad API read-back after replacement: re-run the guarded replacement against
  the backed-up original, reapply metadata with the title spec, and read back
  again. Never delete a backup because a local conversion succeeded.
- Truncated item (Wen-tzu incident): hard-delete the defective item by API,
  re-upload the complete backup, request a scan and prove full duration and
  size before reapplying metadata. A library total that "looks right" is not
  proof.

## FAQ

**Why one-pass?** Our old MP3s are themselves a lossy generation of the
YouTube WebM; MP3 → Opus adds audible loss (the operator heard the WebM as
cleaner). Re-download by `videoId` and encode once. If the source is gone, the
MP3 fallback is allowed but must be recorded as `one_pass: false`.

**Why 40k, and what did it save?** RFC 7587 puts 28–40 kbit/s in the
fullband-speech range; the operator picked 40k after ABX on speech and intro
samples. The four AMA books went from **1,056 → 0,336 GiB (−68,1 %)**. For
53 Sutras the previous-lane measurement is **59,440,556 → 19,065,988 bytes**
one-pass at 40k (source WebM 58,912,824 bytes); 32k is lighter but was not
preferred on the same content, and 48k is the operator's step-up when intro
music matters.

**Does iOS play Opus?** ABS's FAQ documents iOS Opus support and direct play
in a recent ABS app (issue #553, iOS 18.4.1). Still verify on the real device
before applying to the whole library.

**When AAC or MP3?** If the device refuses Opus, use `aac64` (AAC-LC mono).
If that also fails, or the `item_id`/extension must stay stable, use `mp364`
as last resort; ABS has known seeking issues in very long MP3 files. xHE-AAC
is forbidden, and UI clicks are never the fix.

**Where is the skill registered?** The real registry, `skill-registry.md`
under the gitignored `.atl/` directory, is machine-local and must be refreshed
with `/skill-registry:refresh` after a skill change. Do not hand-edit it or
commit it; this repo carries the skill files and this guide as the durable
source.

## References

- Convention (SSOT): `docs/conventions/audio-optimization.md`.
- Skill: `.agents/skills/audio-optimization/SKILL.md`.
- Research and A/B protocol: `docs/research/abs-audio-optimization-engine.md`.
- Harness: `scripts/abs-audio-optimize.py`; metadata: `scripts/abs-metadata-enrich.py`.
