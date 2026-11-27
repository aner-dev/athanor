# ODD: audiobook-url-ingest — YouTube URL to organized ABS entry

Status: Active (Date: 2026-11-21)
Branch `feat/audiobook-url-ingest` (worktree `homelab.feat-audiobook-url-ingest`)
Lane: L2-L3 local for the wrapper and offline tests; the explicit live ABS apply is an operator-authorized step recorded in this document
Base: forgejo/main d27c9f72aa8257cb50d358bc7c148e75c6cb0e58
TDD: on (offline tests for identity gate and URL orchestration before live apply)
Delegation: inline parent; repo-wide explorer evidence recorded in L3
Risk: item 2 (live ABS state mutation), item 3 (shared metadata/collection contract), item 5 (yt-dlp egress/download path); independent verifier required before merge

Header: add a thin `mise run audiobook:url-ingest` wrapper that reuses the already-deployed yt-dlp → ffprobe/opus40 → ABS upload → metadata-enrichment harness, generalizes the AMA identity gate, and ingests the seven supplied URLs into the existing `audiobooks` library and `AMA Audiolibros` collection with exact-title/codec/duration/collection read-back.

## Specs

- **S1:** "necesito todos esos en ABS y obviamente con toda la organization y metadata enrichment"
- **S2:** "¿Qué opinas? Te voy a pasar dos URL de ejemplo, ahora mismo:" — followed by seven YouTube URLs, not two.
- **S3:** URLs to ingest, verbatim:
  - `https://www.youtube.com/watch?v=NS8I5GjTVpA&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=vA3ph2vPGyg&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=ursH3fMkJNU&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=DMUztRYHPaY&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=JECswDISL4s&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=cU8RBNHpp3I&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
  - `https://www.youtube.com/watch?v=KJPcQ7ZEULg&pp=ygUWYW1hIGF1ZGlvbGlicm9zIHBsYXRvbg%3D%3D`
- **S4:** "proseguí"

## Tasks

- [ ] T1 Verify canonical evidence and open this lane (S1-S4) Route: inline Commit: this slice (odd/tasks/audiobook-url-ingest.md)
- [x] T2 Generalize AMA identity gate from one hardcoded channel/id to a verified allowlist (S1,S3) Route: inline + tests Commit: this round (scripts/abs-metadata-discover.py)
- [x] T3 Implement `mise run audiobook:url-ingest` thin wrapper over existing scripts (S1,S3,S4) Route: inline + tests Commit: this round (scripts/audiobook-url-ingest.py)
- [ ] T4 Generate and validate seven title specs with `--check`/dry-run before any write (S1,S3) Route: inline Commit: running
- [ ] T5 Operator-authorized live apply and ABS read-back for seven items (S1,S3,S4) Route: inline + host-plane credential Commit: pending
- [ ] T6 Signed commits, PR, CI, independent verifier and merge (S1-S4) Route: inline + gt CLI Commit: pending

## Log

- L1: user verbatim 2026-11-21: "Ok, perfecto, este es un docs steel interesante. Y ya entiendo la funcionalidad del pod y también la funcionalidad de la VPN en SoulSic. Entonces, ¿queda algo más por hacer? Quizá tengo que hacer un test con un audiolibro. Y también tengo un YTDLP Workflow donde simplemente le paso la URL a la gente y ya lo inyecta en audiobookshelf. Pero entonces deberíamos quizá integrar esas dos funcionalidades en el mismo micrun. Ya que el workflow sigue siendo at high level lo mismo, de ser que la gente que convierta una URL dada en un audiobookshelf entry. ¿Qué opinas? Te voy a pasar dos URL de ejemplo, ahora mismo:" followed by the seven URLs in S3 and "necesito todos esos en ABS y obviamente con toda la organization y metadata enrichment".
- L2: user verbatim 2026-11-21: "proseguí".
- L3: Explorer census. Canonical main has no yt-dlp Job/CronJob in `apps/`; the working URL→ABS path is host-plane and API-based. Evidence: `odd/tasks/abs-youtube-ama.md:43-51` (existing `audiobooks` library id `d4c2b5ba…`, collection `AMA Audiolibros` id `c226a99c…`, `/api/upload` creates the channel directory, 4 prior AMA works verified by read-back), `scripts/abs-batch-upload.py:99-108,147-160`, `mise/tasks/audiobookshelf/metadata-enrichment:2-12,31`, `scripts/abs-audio-optimize.py:209-217`, `docs/conventions/audio-optimization.md:4-20`. The discoverer hardcodes `KNOWN_IDENTITY = "AMA Audiolibros:uJEYcCgZ7mI"` at `scripts/abs-metadata-discover.py:37-38,143-152`; this must become a verified allowlist before arbitrary AMA videos can be prepared.
- L4: Decision. Keep `audiobook:ingest` (host file → PVC) separate from `audiobook:url-ingest` (URL → audio → ABS API upload). They share ABS library resolution, scan and exact-title read-back, but differ in acquisition, egress, one-pass opus40 evidence and destructive replacement. A single implementation would couple two different sources and break existing contracts/tests.
- L5: Live apply is authorized by L1/L2, but will be executed only after seven `--check`/dry-run passes and an independent verifier PASS. No library creation, no provider `match`, no P3/P4 vault writes, no silent re-encode, and no WAV deliverable. The `AMA Audiolibros` collection is grouping inside the existing `audiobooks` library, not a new library.
- L6: Independent verifier found six warnings before apply. Fixed all: (a) `--library` now flows into generated specs; (b) `--apply --dry-run` no longer writes, dry-run wins; (c) duplicate titles inside one batch fail before the second download; (d) dry-run now performs real yt-dlp metadata dump plus `abs-metadata-discover.py --check` for every URL, with no download/upload; (e) final read-back uses `media.audioFiles[0]` duration/size/codec, asserts drift ≤ 1 s / 0.5 %, exact title and collection membership; (f) guide corrected to `audiobook:url-ingest`. Final offline suites: 26 tests OK after the WebP fix below.
- L7: First live apply failed in 4 s at preflight: yt-dlp returned `maxresdefault.webp` and the cover gate accepted only JPEG/PNG. Added `ensure_cover_bytes()` which converts WebP to JPEG via the already-installed ffmpeg, writes `cover.jpg`, and revalidates magic bytes. New offline test covers the conversion. Real 7-URL dry-run after all fixes: `checked=7`, seven unique titles `La República`, `El Banquete o del Amor`, `Timeo`, `Cármides`, `Critón o del deber`, `Critias o de la Atlántida`, `De la Brevedad de la Vida`. Live apply retried as job-2.
- L8: Second live apply ran 28 min and failed on the third video (`ursH3fMkJNU`) with YouTube `HTTP 403` on DASH https formats. Censo showed zero target items in ABS and two already-encoded `.opus` files plus two manifests in `/tmp`; no upload had happened. Added automatic resume (reuse an existing `<video_id>.opus`) and HLS audio-only fallback `-f 234` after a failed `bestaudio/best`; measured fallback succeeds for that video (`ursH3fMkJNU.mp4`, 256,818,868 bytes). Offline suite 29 tests OK. Resumed apply running as job-3.
- L9: Third live apply failed at the optimizer guard: HLS format 234 measured 15,595.138717 s vs metadata 15,741 s (0.93 % drift). The guard was kept; no source was silently accepted. Measured HTTPS m4a format 140 for the same video: 15,740.830476 s / 254,568,279 bytes (drift 0.17 s). Download strategy changed to ordered formats (`bestaudio/best`, `140/...`, `251/...`, `234`) with per-candidate duration validation against `yt-dlp` metadata and deletion of drifted temp sources. Offline suite 29 tests OK. Resumed apply running as job-4.
- L10: Fourth live apply reached opus40 for `ursH3fMkJNU` and failed with `No space left on device`: `/tmp` was 4.9 G and 100 % full while `/home` had 249 G free. Added `AUDIOBOOK_URL_WORK` env override for the transient work root and documented it. Moved the 3.5 G work directory (two reusable `.opus`, backups, dumps) from `/tmp` to `/home/aner/.cache/audiobook-url-ingest`; `/tmp` back to 24 %. Resumed apply as job-5 with the larger filesystem.
- L11: Fifth apply encoded all seven sources but failed at upload because a source named `ursH3fMkJNU.140.m4a` produced `ursH3fMkJNU.140.opus` while the uploader expects `<videoId>.opus`. Canonicalized optimizer output with `os.replace`, copied the existing 79.7 MB opus to the canonical name, and resumed. Sixth apply completed upload + metadata for all seven, but the final read-back crashed because `/api/collections` returns `{"collections": [...]}` and `coverPath` lives under `media`, not at item top level. Fixed `collection_view()` and cover read-back; no upload was repeated.
- L12: Live verification after the read-back fix: collection `c226a99c-8725-4b06-af72-18f7f2aa309c`, seven items — `Cármides` (`c13288aa…`), `Critón o del deber` (`2812aeaa…`), `Critias o de la Atlántida` (`3bec3ecf…`), `De la Brevedad de la Vida` (`fc1410ce…`), `El Banquete o del Amor` (`1b4474ce…`), `La República` (`886b79c5…`), `Timeo` (`0394abb0…`). All report `codec=opus`, exact durations/sizes, `collection_ok=true`, `cover=true`. ABS library total 14 (7 prior + 7 new). No duplicate upload and no live API mutation after the fix.
