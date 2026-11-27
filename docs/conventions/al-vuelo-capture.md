# al-vuelo capture — convention (SSOT)

Status: normative for `feat/al-vuelo-capture-bridge` (T1–T5, S1–S6). This is a
one-way bridge: a spoken idea attached to a readable position becomes a note
stub in an explicitly authorized vault. It never writes back to Komga, never
patches a reader, never forks Komga, and never touches a live cluster.

## Scope

| In scope | Contract |
| --- | --- |
| Locator | JSON object validated by `scripts/al-vuelo/locator.py` against `scripts/al-vuelo/schema/locator.schema.json`. |
| Read state | Read-only GETs to the registered book's read-progress and progression paths; env-provided base URL and API key. |
| Voice capture | `capture` calls the existing transcript pipeline (`podcast-transcribe.py` → `spoken-source-curate.py`) without adding ASR. |
| Note stub | One `001 - captura/` note per capture: `origen: voz`, work/author/chapter/page, timestamped transcript, callout metadata, `[!]` derived ideas. |
| Manifest | One additive JSONL row per capture in the curator's `anexos/fuentes-audio/manifest.jsonl`. |

| Non-goal | Boundary |
| --- | --- |
| Reader annotations | Komga has no annotation API in scope. The reader is never patched, forked or written to. |
| OCR / vision | Comic/manga capture is **sin OCR ni visión**: the operator names the page and speaks the idea; the note records the page and the spoken idea only. |
| Reverse channel | No note-to-cluster sync, no Komga PATCH, no webhook, no live kubeconfig. |
| Real vault by default | No baked-in vault root and no home-relative fallback; `--vault` is mandatory and absolute. |
| Credentials in files | No API key in argv, locator, registry, note, manifest, fixture or documentation. |

## Locator contract

| Field | Type | Rule |
| --- | --- | --- |
| `work_id` | string | Stable registry id; must be registered before any state read or write. |
| `kind` | enum | `ebook`, `pdf`, `comic`, `manga`. Comic/manga use the page + spoken idea method; no visual inference. |
| `chapter` | integer ≥ 1 | Chapter number spoken by the operator (e.g. capítulo 15). |
| `page` | integer ≥ 1 | Page named by the operator; for visual works it is the only spatial anchor. |
| `fragment` | optional string | One short line naming a section/fragment on that page; never a detected panel or bounding box. |
| `sha256` | 64 lowercase hex | Digest of all *other* fields, canonicalized as UTF-8 JSON with sorted keys and no whitespace. It is the pointer's identity, not an audio hash. |
| `progress_source` | string | `komga:/api/v1/books/{id}/read-progress`; matched exactly against the adapter's source. |

A digest mismatch, missing field, unknown field, unsupported `kind` or
unregistered `work_id` fails closed before any HTTP GET, ASR call or vault
write. Reuse `locator.canonical_bytes()` / `locator.digest_for()` rather than
reimplementing serialization.

## Komga state adapter

`scripts/al-vuelo/komga_state.py` reads two paths for the registered
`komga_book_id`:

1. `/api/v1/books/{id}/read-progress` → positive `page` and boolean `completed`.
2. `/api/v1/books/{id}/progression` → numeric `percentage` in `[0, 100]`.

The base URL comes from `AL_VUELO_KOMGA_BASE_URL` (bare `http(s)` URL, no
embedded credentials or query) and the API key from `AL_VUELO_KOMGA_API_KEY`,
both read from the one process environment. The key is sent as a bearer header
only; it is never printed, echoed in errors, stored in artifacts or accepted
as a CLI flag. Both GETs are mandatory. Page/completed disagreement between
the endpoints, a mismatched `progress_source`, or a locator page beyond the
reported page on an unfinished book is a fail-closed state error.

## Note stub and metadata

Frontmatter carries `origen: voz`, `work_id`, `title`, `author`, `kind`,
`chapter`, `page`, optional `fragment`, `sha256` (locator digest),
`transcript_sha256` (frozen transcript digest), `progress_source`,
`progress_percentage`, `color`, `source_id` and `date`. The body carries:

- the work heading with chapter and page;
- one Obsidian callout for the chosen color: `importante` → `[!important]`,
  `idea` → `[!idea]`, `pregunta` → `[!question]`;
- the exact `[HH:MM:SS]` transcript lines from the existing pipeline;
- an `Ideas derivadas [!]` block where every derived line is marked `[!]`,
  explicitly pending human review and never asserted as a fact about the work;
- verification references to the frozen snapshot and worksheet.

Color lives in note metadata; no reader highlight, OCR or vision step is
introduced. Notes are atomic (one idea per capture) and created new-file-only.

## Modes and writes

| Mode | Reads | Writes | Authorization |
| --- | --- | --- | --- |
| `--check` | Locator, registry, audio metadata, two Komga GETs | none | any operator |
| `--dry-run` | same as check | none | any operator |
| `--apply` | same as check + existing ASR/curator | temp transcript in a system temp dir; curator artifacts; one note; one manifest row | explicit `--vault` plus `AL_VUELO_VAULT_WRITE=1` in the process |

Exit codes: `0` ok; `2` input/credential/authorization; `3` unregistered work;
`4` Komga state; `5` write gate; `6` existing pipeline failure. Errors are
single `error: ...` lines on stderr without credential values.

## Relation to the transcript pipeline artifact contract

`docs/conventions/transcript-pipeline.md` stays authoritative for snapshot,
worksheet, capture stub, atomic-note and manifest shapes. This bridge adds a
locator-scoped route into `001 - captura/`; it does not replace the curator's
routing stub, does not curate atomics automatically, and does not wire RAG or
a reverse channel. The al-vuelo manifest row is additive and names both the
locator digest and the transcript digest so a human can trace every derived
idea back to frozen evidence.
