# Manual audiobook ingest — design and operator guide

Status: Active design for `feat/audiobook-manual-ingest`.
Owner: host operator. Consumer: Audiobookshelf (`audiobooks` library).

## 1. Purpose and non-goals

`mise run audiobook:ingest` turns **one host path** (a file or a directory of tracks) into a playable Audiobookshelf item. It is deliberately ergonomic: no required flag list, no schema to learn, no live-cluster command to remember.

This task does **not**:

- make the host directory a second library root;
- add a `hostPath` mount or expose the PC filesystem to ABS;
- create, delete or reconfigure ABS libraries;
- run provider matching, fetch catalog metadata or touch P3/P4 vault content;
- rewrite audio bytes, tags or the existing torrent-produced library;
- delete the staged source on failure.

The single source of truth remains the shared claim. The host is an **ingress**.

## 2. Source-of-truth and path contract

```text
HOST (ingress, not SSOT)
  ~/Downloads/book.m4b
        |
        | mise run audiobook:ingest + kubectl cp
        v
K8S claim qbittorrent-data (RWO xfs, Longhorn retain)
  /data/torrents/incomplete/manual-ingest/<source-id>/   <- staged bytes
  /data/media/audiobooks/<Title - Author>/               <- SSOT, hardlinks
      audio files
      .free-audiobook-import.json                        <- provenance
        |
        | ABS library "audiobooks" mounts media/audiobooks at /audiobooks
        v
  Audiobookshelf UI item
```

Why the pod mounts the **whole** claim at `/data` instead of the `media/audiobooks` subPath:

- `link(2)` between two `subPath` views returns `EXDEV`; the repo measured this and rejected the three-subPath qBit shape (`apps/media/qbittorrent/base/helm-release.yaml`).
- One vfsmount for source and destination keeps inode/device identity, so the import is a hardlink and never a silent copy.
- Two volume entries pointing at the same PVC hang the kubelet at `ContainerCreating` (`docs/til/2026-11-17-komga-double-volume-entry.md`). The pod manifest has exactly one `volumes:` entry.

ABS continues to read its bounded `/audiobooks` subPath. Nothing else changes in its deployment.

## 3. Ergonomic UX contract

| Invocation | Behavior |
|---|---|
| `mise run audiobook:ingest` | Shows a numbered picker of recent audio files in `~/Downloads` and cwd, then prompts for missing identity and confirmation. |
| `mise run audiobook:ingest <path>` | Uses the path; derives identity defaults from the filename; prompts only where confidence is low. |
| `mise run audiobook:ingest <path> --dry-run` | Prints the plan, never prompts, touches no cluster and no API. Diagnostic default. |
| `mise run audiobook:ingest <path> --yes --json` | Automation form: zero prompts, machine-readable result. Requires `--title` and `--author`, or a `Title - Author` filename. |

Prompt order is fixed and progressive:

1. **Source** — path or numbered choice, size and sha256 shown.
2. **Identity** — title, author, source id, rights note, each with a suggested default; Enter accepts the default.
3. **Destination** — exact library path and ABS library name shown once.
4. **Confirm** — `w` writes, `i` repeats the plan, `q` cancels. Nothing is written before `w`.

Advanced flags (`--title`, `--author`, `--source-id`, `--license`, `--library`, `--timeout`, `--url`) exist for scripts and for correcting a wrong guess. The normal human path does not need them.

Exit codes are enforced by the wrapper:

| Code | Meaning |
|---|---|
| `0` | plan printed, write verified, or operator cancelled |
| `1` | operational failure: importer, cluster command, ABS scan or read-back; staged pod is kept |
| `2` | usage error: no source, unsupported extension, missing identity with `--yes` |

## 4. Record and provenance

Manual records are honest about their origin:

```json
{
  "source": "manual",
  "source_id": "manual:<first-12-of-sha256>",
  "title": "...",
  "author": "...",
  "license_url": "local-manual",
  "runtime_seconds": 0,
  "narrators": [],
  "audio_bytes": 430084,
  "audio_file_count": 1,
  "captured_at": "2026-11-21T12:34:56Z",
  "source_sha256": "<sha256 of exact bytes>"
}
```

- For one file, `source_sha256` is the hash of its bytes.
- For a directory, it is a stable hash over sorted `(name, sha256)` pairs; creation order does not change it.
- `license_url: local-manual` is a rights **note**, not a claim of public domain. The operator must already be entitled to import the bytes.
- `runtime_seconds: 0` means "not measured here"; do not treat it as a duration fact.
- Torrent fields are absent because this source has no BTIH.

The importer requires and validates `title`, `author`, `audio_file_count`, `audio_bytes`, `source_sha256` and `captured_at`. The source suffix is preserved: the orchestrator passes `--suffix .m4b`, `.mp3`, etc. to the importer, so bytes and filenames are never rewritten. A directory with mixed audio extensions is rejected; use one format per ingest. See `docs/guides/free-audiobook-import-writer.md` and `scripts/free-audiobook-import.py`.

P0 identity lives in the library sidecar; P3/P4 stay in the vault per `docs/conventions/metadata-enrichment.md`. The sidecar is `.free-audiobook-import.json`, never ABS's `metadata.json`.

## 5. Cluster execution contract

The orchestrator creates a throwaway pod in `media`:

- image: the already-pinned `python:3.13-alpine` digest used by qBit's init container (no new pin);
- command: `sleep 3600`, terminated by the task on success;
- identity: uid/gid 568, `fsGroup: 568`;
- PSS-restricted: `runAsNonRoot`, `allowPrivilegeEscalation: false`, drop `ALL`, `RuntimeDefault`;
- one volume entry: `persistentVolumeClaim: qbittorrent-data` mounted at `/data`.

Sequence:

1. `kubectl apply -f -` with the manifest.
2. `kubectl wait --for=condition=Ready`.
3. `mkdir -p /data/torrents/incomplete/manual-ingest/<source-id>`.
4. `kubectl cp` each audio file, the record and the importer script into the pod.
5. `kubectl exec python3 /tmp/free-audiobook-import.py --record ... --source ... --dest-root /data/media --suffix <ext>`.
6. Resolve the ABS library by exact name, `POST /api/libraries/<id>/scan`.
7. Poll library items for an exact title match, then re-read the item detail by id.
8. Remove only this run's stage directory and delete the pod.

Count-only growth or a successful scan response is **not** success. The item must be visible by exact title and confirmed by detail GET.

## 6. ABS and credential boundary

- Library: exact unique name `audiobooks`, resolved through `GET /api/libraries`. No match or multiple matches is a hard failure. The task never creates a library.
- Credential: `ABS_API_KEY` from OpenBao `secret/host/agent/abs` (key `abs_api_key`), exported into the one process. Legacy `ABS_TOKEN` is accepted as fallback. `ABS_URL` optionally overrides the base URL.
- The token is used only as an HTTP `Authorization: Bearer` header. It is never in argv, stdout, stderr, plan output, JSON output or logs.
- No provider `match`, no stats, no collections, no vault writes. See `docs/conventions/spoken-library-metadata-as-code.md`.

## 7. Failure ownership and recovery

| Failure | Behavior | Operator action |
|---|---|---|
| unsupported extension / no source / missing identity with `--yes` | exit 2, no cluster call | fix input and rerun |
| importer collision, count or byte mismatch | exit 1, pod kept, stage kept | inspect `kubectl -n media logs`/`exec`, choose a new destination or remove the conflicting library dir deliberately |
| ABS item not visible after scan | exit 1, pod kept, stage kept | check ABS UI/library name, then rerun after resolving; do not re-copy blindly |
| operator cancels at confirm | exit 0, nothing written | none |
| successful verification | stage and pod deleted | none |

The task never deletes source audio on failure. On success it deletes only the `/data/torrents/incomplete/manual-ingest/<source-id>` directory it created.

Manual cleanup of a failed run:

```text
kubectl -n media get pod audiobook-ingest-<pid>
kubectl -n media exec audiobook-ingest-<pid> -- ls -la /data/torrents/incomplete/manual-ingest
kubectl -n media delete pod audiobook-ingest-<pid> --ignore-not-found
```

Delete staged bytes only after you have decided whether to keep them for diagnosis.

## 8. Testability

All cluster and ABS effects are injected through a runner and an ABS adapter. The offline suite (`tests/scripts/test-audiobook-manual-ingest.py`) asserts:

- stable manual provenance and filename identity defaults;
- prompt defaults, re-prompt and non-TTY failure;
- dry-run makes zero runner/API calls;
- write flow uses exactly one PVC volume, no `subPath`, the pinned image digest, the whole `/data` mount, and the existing importer;
- scan and exact-title detail read-back happen before success;
- success cleans the pod; failure keeps it and reports it;
- the token never reaches stdout, stderr or any argv.

No test talks to a live cluster or ABS. The live path is operator-run post-merge.

## 9. Sample session

```text
$ mise run audiobook:ingest ~/Downloads/The_Legends_Vol4.m4b
audiobook:ingest: source: /home/aner/Downloads/The_Legends_Vol4.m4b
audiobook:ingest: title: The Legends, Volume 4 | author: Louis Ginzberg
audiobook:ingest: source_id: manual:6311d6b1e89a | sha256: 6311d6b1…64cd00
audiobook:ingest: destination: /data/media/audiobooks/The Legends, Volume 4 - Louis Ginzberg
audiobook:ingest: ABS library: audiobooks (exact name, never created by this task)
Title [The Legends, Volume 4]:
Author [Louis Ginzberg]:
Source id [manual:6311d6b1e89a]:
Rights note [local-manual]:
Write + scan + verify [n]: w
audiobook:ingest: ready: The Legends, Volume 4 -> item-3f9c
```

## 10. References

- `odd/tasks/audiobook-manual-ingest.md` — specs, tasks and evidence log.
- `mise/tasks/audiobook/ingest` — the only supported entry point.
- `scripts/audiobook-manual-ingest.py` — orchestrator.
- `scripts/free-audiobook-import.py` — hardlink writer.
- `docs/guides/free-audiobook-import-writer.md` — audio-byte writer contract.
- `mise/tasks/cluster/media-seed` — RWO-crossing precedent.
- `apps/media/audiobookshelf/base/README.md` — ABS mount and credential facts.
- `docs/adr/114-arr-stack-media-storage.md` — one shared filesystem for hardlinks.
