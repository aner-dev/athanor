# ABS YouTube AMA integration
Status: Closed
Lane: feat/abs-youtube-ama

## Specs

**S1** — "Audiobookshelf integration anda bastante bien. Hicimos muchos updates e integration de features en el último World Tree. Así que podés con el current harness integrar esas cuatro URLs en Audiobookshelf."

**S2** — "Es muy claro que tienen que ir en AMA audiolibros de ABS, y deberías saber el destino exacto through API calls~"

**S3** — URLs (verbatim, including the tracking parameter on the first one):
- `https://www.youtube.com/watch?v=_r9d4Mq0keE&pp=ygUeYW1hIGF1ZGlvbGlicm9zIHJ1ZG9sZiBzdGVpbmVy`
- `https://www.youtube.com/watch?v=NJ0FkMyv1fw`
- `https://www.youtube.com/watch?v=ex9TKfHTEdY`
- `https://www.youtube.com/watch?v=4PyyBCRpco8`

**S4** — "Harness completo": download/convert, upload into AMA Audiolibros library through ABS API, evidence, PKM notes and committed lane.

**S5** — Verified titles/channel (YouTube oEmbed, 2026-11-20):
- `_r9d4Mq0keE` — "Rudolf Steiner - Cómo Alcanzar el Conocimiento de los Mundos Superiores (Un Camino de Iniciación)" — AMA Audiolibros
- `NJ0FkMyv1fw` — "Siddharta Gautama Buda - Los 53 Sutras de Buda (Audiolibro Completo en Español) \"Voz Real Humana\"" — AMA Audiolibros
- `ex9TKfHTEdY` — "Lao Tse - Hua Hu Ching (Meditaciones Taoístas) [Audiolibro Completo en Español] \"Voz Real Humana\"" — AMA Audiolibros
- `4PyyBCRpco8` — "Lao Tse - Wen-tzu (Audiolibro Completo en Español)" — AMA Audiolibros

## Tasks

- **T1** (S1-S5): verify preconditions (ABS reachability, API key via host plane, library census), run dedup gate, record exact library/folder resolved by API. Commit: `32e77f381` + `aac7fa4a0`.
- **T2** (S3-S4): download and convert the four URLs to audio-only files with sidecars in the established media path; capture provenance. Commit: `de6a21531`.
- **T3** (S2-S4): upload to the AMA Audiolibros library by API and verify by read-back (item count and titles). Commit: `d37fb780e` + `80d371e89`.
- **T4** (S1-S4): PKM notes and metadata descriptors for the four works, using the existing discovery/enrichment contract. Commit: `de6a21531`.
- **T5** (S1-S5): final checks (`git diff --check`, offline tests, base integrity), record evidence and close the tracker. Commit: `aaa0bb60c` + `7806db6b3`.

## Log

**L1** (user, verbatim): "https://www.youtube.com/watch?v=_r9d4Mq0keE&pp=ygUeYW1hIGF1ZGlvbGlicm9zIHJ1ZG9sZiBzdGVpbmVy\n\nhttps://www.youtube.com/watch?v=NJ0FkMyv1fw\nhttps://www.youtube.com/watch?v=ex9TKfHTEdY\nhttps://www.youtube.com/watch?v=4PyyBCRpco8\n\nAudiobookshelf integration anda bastante bien. Hicimos muchos updates e integration de features en el último World Tree. Así que podés con el current harness integrar esas cuatro URLs en Audiobookshelf."

**L2** (user, verbatim, answer to destination/scope questions): "ejecutá toda la integracion siguiendo el harness, deberias tener toda la guia necesaria. Si no lo tenes claro, quizá hay que extenderlo. Es muy claro que tienen que ir en AMA audiolibros de ABS, y deberias saber el destino exacto through API calls~" / "Harness completo".

**L3** (2026-11-20): oEmbed lookup identified all four URLs as complete audiobooks by the AMA Audiolibros channel; classified as audio-only for ABS, not YouTube video/Jellyfin. Lane opened off `forgejo/main`; current `feat/abs-oidc` worktree left untouched.

**L4** (2026-11-20, T1 decision): live API census: `/api/me` → 200 (`admin`, root); libraries are `audiobooks` (id `d4c2b5ba-cfd4-4a66-adce-3fb726a22ca4`, folder `/audiobooks`, 3 items) and `podcasts` (id `503b4c65-b9ca-4306-aa4c-2e0a4d2d6159`, 0 items). No `AMA Audiolibros` library exists; a create attempt returned `Invalid folder directory "/AMA Audiolibros"`. Source reading (ABS v2.38.0 `Library.js`, `CollectionController.js`, `MiscController.js`, official docs): a library owns folders, mediaType, metadata precedence, permissions and stats; a collection is the native within-library grouping and does not move files; `/api/upload` auto-creates the destination directory with `fs.ensureDir`. **Decision:** keep `mediaType: book` in the existing `audiobooks` library, group the four works in a collection named `AMA Audiolibros`, and let the uploader create the channel directory. No new library, no direct PVC mutation. Dedup gate: the vault already has text notes for Steiner's "Cómo alcanzar..." and "53 sutras" → those two are linked, not transcribed; Hua Hu Ching and Wen-tzu are audio gaps.

**L5** (2026-11-20, T2-T4 evidence): downloaded four audio-only MP3s with yt-dlp (128 kbps) into ephemeral `/tmp/ama-abs-download`; durations 26922/3715/7665/8815 s. Uploaded through `scripts/abs-batch-upload.py` into `audiobooks` (folder `63963f4a-0535-45e3-b49b-6cfb35c57216`); library total 3 → 7 verified by API read-back. ABS created each channel item path itself (`fs.ensureDir`), so no direct PVC mutation. Created collection `AMA Audiolibros` (`c226a99c-8725-4b06-af72-18f7f2aa309c`) via the corrected applier; it holds all four item ids. Metadata/covers applied and re-read: titles/authors/narrators/es/24-31-13-26 genres/coverPath present. Second `--apply` pass: `0 updated / 5 unchanged / cover unchanged / collections +0 -0 / readback ok` for all four. Four draft notes in `~/pkm/001 - captura/Videos/` with the a-d admission gate; Steiner and 53 Sutras marked `dedup: linked` to existing text notes, Hua Hu Ching and Wen-tzu `gap`.

**L6** (2026-11-20, harness fixes): `abs-metadata-enrich.py` had two real defects found against ABS v2.38.0 `CollectionController.js`: creation sent only `name` (endpoint requires `libraryId` + non-empty `books[]`) and membership used `/books` with `bookId` (real route is `/book` with `{id}`). Both fixed, fake client updated to the real contract, 37 offline tests green. `scripts/abs-batch-upload.py` also tolerates the scan trigger's non-JSON body: proof is the item-count read-back, not the scan response.

**L7** (2026-11-20, closure): `git diff --check` 0 findings; `python3 -m unittest tests/scripts/test_abs_metadata_enrich.py tests/scripts/test_abs_metadata_discover.py` 37 tests OK; four per-title `--check` validations pass. Risk: item 3 — the collection contract others consume changed (`/books`→`/book`, create payload), pinned by the updated fake-client tests; item 5 — the upload mutates live ABS state, verified by API read-back. No library was created, no secret value entered a file or transcript, no UI click was used.

**L8** (2026-11-20, T3-T5 repair): prior evidence recorded the truncation on defective item `b43f3d63-0e04-4a30-9605-4177c404307d`: ABS had `179044352 bytes / 11190.24525 s` vs the complete MP3 `520709420 bytes / 32544.287354 s`. That defective item was hard-deleted by API (`DELETE /api/items/b43f3d63-0e04-4a30-9605-4177c404307d` → HTTP 200) and the complete 520,709,420-byte / 32544 s MP3 was re-uploaded as title `Wen-tzu` with a scan requested. In one shell the credential was materialized without printing it (`eval "$(mise run bao:auth)"` then `export ABS_API_KEY="$(bao kv get -mount=secret -format=json host/agent/abs | jq -r '.data.data.abs_api_key // empty')"`). `GET /api/libraries/d4c2b5ba-cfd4-4a66-adce-3fb726a22ca4/items?limit=10000` matched exact title `Wen-tzu` once (`exact_title_matches=1`); `new_item_id=6688e593-752c-45a6-9741-e84b9b56f844`. `GET /api/items/6688e593-752c-45a6-9741-e84b9b56f844` measured `duration_s=32544.287354`, `size_bytes=520709420`, filename `4PyyBCRpco8.mp3` — complete, so nothing else was deleted. `python3 scripts/abs-metadata-enrich.py --apply --title config/spoken-library/titles/wen-tzu/title.json` → verbatim `apply: 6 updated / 1 unchanged / cover updated / collections +0 -0 / readback ok`; second identical pass → verbatim `apply: 0 updated / 5 unchanged / cover unchanged / collections +0 -0 / readback ok`. `GET /api/collections`: `AMA Audiolibros` id `c226a99c-8725-4b06-af72-18f7f2aa309c` contains exactly `["4b0ef0a0-8642-4339-8761-3a8980aa5371","dc399588-8e33-492e-bb85-dd3991ac4a1b","ca6cee71-d763-4ce3-8611-8c0fa9d2098f","6688e593-752c-45a6-9741-e84b9b56f844"]`; the deleted id was absent, so no stale-membership `DELETE /api/collections/c226a99c-8725-4b06-af72-18f7f2aa309c/book/b43f3d63-0e04-4a30-9605-4177c404307d` was needed. Final post-apply readback: `{"id":"6688e593-752c-45a6-9741-e84b9b56f844","title":"Wen-tzu","duration":32544.287354,"size":520709420,"coverPath":"/metadata/items/6688e593-752c-45a6-9741-e84b9b56f844/cover.jpg"}`. No other item was touched; no secret value entered a file or transcript.

**L9** (2026-11-20, PR preparation): branch declared **private** (`git rev-parse @{u}` → `fatal: no upstream configured`; no remote branch contained HEAD) so rebase was allowed per `docs/conventions/update-strategy.md` rule 4 cited in `AGENTS.md:104`. Rebased onto `forgejo/main` `919e2896d` with `git rebase --exec 'git commit --amend --no-edit -S -s'`: all 7 commits verify `G` and carry `Signed-off-by`; no `Co-Authored-By`. Fresh read-only review returned **CONDITIONAL GO**: scope, secret scan, signatures, tests, collection contract and uploader all met. It flagged two pre-PR verdicts that are gaps, never passes: `mise run testing:contract` → `INCOMPLETE` (5 cluster probes SKIP, no declared cluster lane; this diff has no Kubernetes manifests) and `mise run testing:workload` → `INCOMPLETE` (`odd/manga-comics-reader/testing-plan.md` is an unrelated T0 skeleton). The human's explicit merge token was given before these gaps were measured. Durable offline probes added in `tests/scripts/test_abs_batch_upload.py`: `42 tests OK`. `Status: Closed` and per-task commit ids recorded above.
