# Podcast ABS ingest (repo-only lane)

Entry point: `mise run podcast:ingest --slug <slug> --check|--dry-run|--apply`.
The wrapper passes every argument unchanged to
`scripts/podcast-abs-ingest.py`; it embeds no credential and writes no vault
file. Transcripts and notes belong to the separate transcript lane.

```bash
mise run podcast:ingest --slug podcast-shawn-ryan-trial --check
mise run podcast:ingest --slug podcast-shawn-ryan-trial --dry-run
mise run podcast:ingest --slug <real-episode> --apply --abs-key-env ABS_API_KEY
```

`--spec-dir` defaults to `config/spoken-library/titles`; `--slug` selects
`<spec-dir>/<slug>/title.json`. `--abs-url` defaults to `ABS_URL`, then
`https://audiobookshelf.athanor.local`. Only `--apply` reads the environment
variable named by `--abs-key-env` (default `ABS_API_KEY`); the key is never a
CLI argument and is never printed.

## Spec contract

The spec is a `config/spoken-library/schema/v1.schema.json` document plus
these podcast-specific rules:

- `library` must be exactly `podcasts`. There is no per-language library:
  `--library podcasts-es` is a usage error, and `--apply` only ever creates or
  reuses one library named `podcasts` with `mediaType: podcast`.
- `metadata.language` is lowercase `en` or `es`. `und` is accepted only when
  `metadata._review_required.language` is `true`; no other value passes.
- `show` is required. `collections` in `title.json` remains the declarative
  repo grouping contract and must be exactly `show:<show>` and
  `language:<language>` — explicit repo P1 groupings, not semantic domains and
  not libraries. Duplicate or extra collections fail closed.
- `cover.mode` is `local_path` or `repo_file`; the declared file must exist.
  `repo_file` paths are repository-relative and stay inside the repo. This lane
  validates the descriptor; it does not upload cover bytes.
- `paths` are local audio files to upload (absolute or repository-relative, no
  `..`). `--check`/`--dry-run` validate their shape; `--apply` requires each
  file to exist and uploads it through `/api/upload`.
- `provenance` is a non-empty v1 list (`url`, `retrieved_at`). No provider or
  channel allowlist is assumed here.

The committed `podcast-shawn-ryan-trial` spec is a clearly marked trial: its
audio path is a placeholder and it is intended for `--check`/`--dry-run`, not
for a live apply. Trial audio lives on the operator's host (`~/.cache/...`
expands to the invoking user's home); the lane fails closed with a clear
error when the file is absent.

## ABS 2.38 finding and podcast fallback

Live evidence on ABS 2.38: the item metadata PATCH was accepted and both items
were reused, but `POST /api/collections` with `{name, libraryId:
podcasts_library_id, books: [item_id]}` returned HTTP 400. The only ABS
collection present belongs to the `audiobooks` library (`mediaType: book`);
the `podcasts` library is `mediaType: podcast`. ABS collections are therefore
not usable for podcast libraries in this version. ABS core is not patched.

Fallback rule: keep `collections[]` in `title.json` as the declarative repo
grouping contract. For `mediaType: podcast`, materialize the validated
`show:<show>` and `language:<language>` entries as `metadata.genres` on the
podcast item through the existing metadata PATCH. Genres already declared in
`metadata.genres` are preserved; values are de-duplicated in declaration
order. No ABS collection object is created, and neither `--apply` nor
`--dry-run` makes or plans a `/api/collections` call.

## Preview / apply boundary

`--check` prints schema + contract validation and the resolved counts.
`--dry-run` prints the exact planned endpoints and payloads, including the
conditional pre-upload scan/resolve step and the metadata PATCH carrying the
collection genres. It contains no collection POST lines. Both are
socket-free, credential-free, and construct no ABS client; a rejected spec
produces no mutation anywhere.

`--apply` is the only write mode. It ensures the single `podcasts` library
(creating it with `mediaType: podcast` only when absent), then scans and
resolves by title or audio basename **before any upload**. If exactly one
existing item matches, it prints `apply: reused id=<item_id>`, skips every
upload, and continues with the metadata/readback steps. If no item matches,
it uploads the declared paths, scans again, resolves the uploaded item,
PATCHes only drifted metadata (`language` and the de-duplicated genres,
including the two validated repo collections), and verifies by reading back
the library items and the item metadata/`libraryFiles`. It never calls the ABS
collections API. Re-running apply is therefore safe: it reuses an existing
item instead of uploading a duplicate and does not re-patch unchanged genres.
Missing audio, unknown language, missing show/collection, missing provenance,
a wrong `mediaType`, an ambiguous item, or readback drift all exit before or
without claiming success. Exit codes: `0` ok, `1` validation/API failure, `2`
usage or missing key.

No token values appear in stdout, stderr, specs, or this document. No
audiobook-specific source or provider gate is part of this lane.
