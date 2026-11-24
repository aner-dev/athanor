# Testing plan — al-vuelo capture bridge (T1–T5, S1–S6)

- **Feature:** `odd/tasks/al-vuelo-capture-bridge.md`
- **Engine / pinned version:** repo-local Python 3 bridge (`scripts/al-vuelo/*`, `mise run al-vuelo:capture`) reusing the existing faster-whisper transcript pipeline; no new ASR engine.
- **Lane:** `L2-L3 local` — offline fake-vault/fake-Komga tests only; no live cluster or real PKM write.
- **Phase:** `post-exec full` — 2026-11-24. Offline fake-vault and fake-Komga suites were executed after implementation; live Komga and real vault writes stay deferred post-merge.

Scope: offline proof of the locator contract, Komga state adapter, voice note
stub, comic/manga method, documentation and credential surface. No commit,
push, live cluster, kubeconfig, secret material, Komga fork, OCR/vision step
or write to a real vault is part of this plan.

## Fixtures and isolation

- Every fixture lives in a fresh `tempfile.TemporaryDirectory(dir="/tmp")`:
  fake vault, works registry, locator, audio clip, injected WhisperModel
  module and fake home directory.
- The fake Komga API is a loopback `ThreadingHTTPServer` on an ephemeral port.
  It serves only the two read endpoints and checks a randomly generated bearer
  key from the process environment. It records requested paths and headers.
- ASR is the existing `scripts/podcast-transcribe.py`, invoked with a fake
  `WhisperModel` module that writes an invocation marker; the test proves the
  ASR was delegated, not reimplemented.
- Subprocess `HOME` points at the empty fake home and bytecode caches are
  disabled, so an implicit home-relative vault write would be visible.
- `--vault` is always explicit. `--apply` additionally needs the scoped
  `AL_VUELO_VAULT_WRITE=1` grant.

## Matrix

| Case | Spec | Mode | Observation |
| --- | --- | --- | --- |
| Locator schema declares all contract fields; `fragment` optional | S4, T1 | unit | required set and kind enum exact |
| Both Komga read paths called in order with a credential header | S4, T1, S2 | `--check` | two GET paths recorded, tracked percentage printed, zero vault files |
| Planned paths printed and nothing written | S6, T2 | `--dry-run` | snapshot/worksheet/note/append lines, `no files written`, zero vault files |
| Note stub with `origen: voz`, work/author/chapter/page, timestamps, callout, `[!]` ideas, sha256, manifest row | S3, S5, T2 | `--apply` | exact artifact set, existing ASR marker, two manifest rows, no credential leak |
| Comic and manga page + spoken idea, no OCR/vision | S3, T3 | `--apply` | page and idea present, callout in metadata, "sin OCR ni visión" stated |
| Ebook and PDF locators accepted | S3, T1 | `--check` | kind reported, no writes |
| Missing locator / digest mismatch / invalid kind | S6, T4 | `--apply`, `--check` | exit 2, no HTTP, no vault files |
| Unregistered `work_id` | S4, T4 | `--apply` | exit 3, no HTTP, no vault files |
| Missing or rejected API key | S2, S6 | `--check` | exit 2/4, status-only error, no key in stdout/stderr |
| Progress mismatch between locator and adapter | S4, T1 | `--apply` | exit 4, no vault files |
| Missing write grant / missing explicit vault | S6 | `--apply` | nonzero, no HTTP, no vault files |
| Mise wrapper front door and no credential flag | T2, S6 | wrapper | dispatch works; `--api-key` rejected |
| Docs, convention and plan declare all modes and boundaries | T5 | read-only | required strings present |

## Commands

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/scripts -p 'test_al_vuelo_capture.py' -v
bash tests/scripts/test-al-vuelo-surface.sh
git diff --check
```

The surface script fails on baked-in vault roots, credential-shaped literals,
real Komga hostnames, or OCR/vision libraries inside the implementation and
documentation surfaces. `git diff --check` covers tracked changes; new files
are additionally checked with `git diff --no-index --check /dev/null <file>`.

## Boundaries and open items

- T6 (commit, SHA, close) belongs to the parent, not this plan.
- Live Komga verification, reader changes, note promotion and any real vault
  write require a separate scoped human grant; this plan deliberately proves
  the opposite (zero writes under the fake `HOME`).
- The locator digest identifies the pointer, not the audio bytes; transcript
  provenance is the curator's `sha256` and is recorded separately.
- Research INDEX row points to the convention as the authoritative doc; no new
  research doc is authored in this slice.
