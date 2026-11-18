# Transcribe Job (batch STT)

CronJob `transcribe` (`suspend: true`, never fires) → clone per batch:

```bash
kubectl create job --from=cronjob/transcribe transcribe-<lote> -n media
```

## What it does

For every audio file in `/work` (`media/transcribe-inbox` subPath of the
family claim) without a `.md` sidecar: faster-whisper (`base` default,
`WHISPER_MODEL` env overrides) → sidecar `.md` with frontmatter
(`status: draft-raw`, model, RTF, `dedup: gap`) + `[HH:MM:SS]` segments.
Idempotent: existing sidecars are skipped, so re-running a batch only
transcribes the new files.

## Pins (pilot-proven 2026-11-18)

- Image `python:3.12-slim-bookworm` + index digest (no custom image).
- `faster-whisper==1.2.1` + `av==14.2.0` (av 19 breaks `decode_audio`;
  av 12 has no 3.12 wheels — pilot measured).
- Model weights: public HF Hub, cached on `transcribe-model-cache` 3Gi
  (`HF_HUB_CACHE=/models`). First pull ~500MB; later Jobs reuse.

## Network

CNP egress ONLY: `pypi.org` + `files.pythonhosted.org` (pip) and
`huggingface.co` + `*.huggingface.co` (weights), all :443. No ingress
(batch Job). DNS inherited cluster-wide.

## Preconditions (human/ops, before first batch)

1. `media/transcribe-inbox` exists in `qbittorrent-data`, owned 568:568.
2. Drop audio there (vendored audio-only preset, or voice memos via the
   host sync in T9). The Job never touches the vault — sidecars stay next
   to the audio until the host-side sync (T9) moves them to the inbox.

## Follow-ups (recorded, never silent)

- Model baked into the image (registry push) if HF pulls ever throttle or
  the egress stance tightens — today that would trade a manifest-only lane
  for an image pipeline.
- `WHISPER_MODEL=small` opt-in per content (pilot: RTF 0.28, slightly
  cleaner segmentation).
