# ODD: free-audiobook-torrent-lane — free torrent audiobook lane

Status: Active (Date: 2026-11-20)
Branch `feat/free-audiobook-torrent-lane` (worktree `homelab.feat-free-audiobook-torrent-lane`)
Lane: L2-L3 local (T6 uses disposable-full k3d validation)
Base: forgejo/main 19ffd5b7a0576312429e6ac0c171be172874a04d
TDD: on (behavior changes get offline deterministic tests)
Delegation: full coordinator + parallel scouts (3+ areas). Coordinator writes ZERO edits before scouts return `path:line` evidence; scouts are evidence-only. Prior scout evidence is recorded in L4 and is reusable.
Risk: item 1 (new writer into the irreplaceable hermit audiobook library) + item 3 (shared qBit/hardlink contract other media consumers use). Independent verifier required in T6.

Header: separate free/torrent audiobook lane — Internet Archive + LibriVox + Open Library as data sources, qBit as byte transport, Audiobookshelf as reader; no paid catalogs, no Audible/Apple/Google/Goodreads, no Soulseek in this lane.

## Specs

- **S1:** "nunca debemos usar catalogos primarios como audible US, apple books/itunres, googleplay y demas PAGOS, nunca usare pagos, el objetivo es usar 100% free y torrent bytes (ya que torrent suele ser el mejor protocolo y ecosystem para donwloading de este tipo de \"media\"). con eso enmente, cambia la research?"
- **S2:** "Ok, esto me hace bastante pensar sobre el Bridge Soul Seek y que capaz sea inútil. Pero armar la línea aparte ya que Internet Archive es una muy buena data source. Y creo que también LibriBox Catalog y Open Library. Planear el ODD de esa deep integration."
- **S3:** "2: https://bookbrainz.org/ se relaciona con esto? Richmond de audiobooks y libros en general, deberíamos analizarlo, si no fue así, leer el PKM."
- **S4:** "quiero tener un metadata enrichment local segun el enfoque polimata y de estudio del PKM que es indiferente a cualquier metrica." + "bookbrainz y demas 'criticos'."
- **S5:** "Quiero buscar un audiolibro de ese libro de gerschom Scholem. Así que búscalo. que sirva de testing" + "gershom scholem - Major Trends in Jewish Mysticism"

## Tasks

- [x] T1 Lane + feature doc + Engram mirror (S1-S5) Route: inline Commit: this slice (odd/tasks/free-audiobook-torrent-lane.md)
- [x] T2 Free metadata SSOT + BookBrainz/PKM reconciliation (S1,S3,S4) Route: scout evidence + inline spec Commit: slice A (docs/research/free-audiobook-metadata-ssot.md)
- [x] T3 Provider gate G1-G5 for Internet Archive + named test artefact (S1,S5) Route: inline spec, operator tick Commit: this slice (odd/free-audiobook-torrent-lane/handoff/t3-provider-gates.md)
- [x] T4 Import writer design for media/audiobooks: qBit hardlink, ABS RO, longhorn-media-retain (S1-S2) Route: workload-decision-review WHAT + inline HOW Commit: this slice (docs/guides/free-audiobook-import-writer.md)
- [x] T5 Offline metadata ingester + mise task + tests from Archive/LibriVox/OpenLibrary dumps (S1,S4) Route: bounded worker + tests Commit: this slice (scripts/free-audiobook-metadata.py)
- [x] T6 k3d validation, CNP/egress and independent verifier for item 1 + item 3 (S1) Route: gentle-ai-verify + L2-L3 local Commit: this slice (odd/free-audiobook-torrent-lane/handoff/t6-verification.md)
- [ ] T7 Docs/ADR if needed, base-integrity, PR and close (S1-S5) Route: inline Commit: final slice
- [x] T8 Remediate verifier findings: audio-byte import writer, provenance fields, narrator parsing, ABS writer-identity contract (S1,S4) Route: bounded worker + tests Commit: this slice (scripts/free-audiobook-import.py)

## Log

- L1: user verbatim 2026-11-20: "Ok, esto me hace bastante pensar sobre el Bridge Soul Seek y que capaz sea inútil. Pero armar la línea aparte ya que Internet Archive es una muy buena data source. Y creo que también LibriBox Catalog y Open Library. Planear el ODD de esa deep integration.\n2: https://bookbrainz.org/\nse relaciona con esto? Richmond de audiobooks y libros en general, deberíamos analizarlo, si no fue así, leer el PKM."
- L2: user verbatim 2026-11-20: "nunca debemos usar catalogos primarios como audible US, apple books/itunres, googleplay y demas PAGOS, nunca usare pagos, el objetivo es usar 100% free y torrent bytes (ya que torrent suele ser el mejor protocolo y ecosystem para donwloading de este tipo de \"media\"). con eso enmente, cambia la research?"
- L3: Analysis decisions. BookBrainz is related, but as a *canonical identity crosswalk*, not as an audiobook source: 6 entities (Work/EditionGroup/Edition/Publisher/Author/Series), no narrator (`BB-689` open), ~112k works vs Open Library ~9.2G editions, core CC0. Evidence: `docs/research/audiobook-engine-curation.md:71`. PKM confirms BookBrainz as "criticos" axis and Open Library as ALLOW first source, with Google Books eliminated by policy; `~/pkm/book-metadata-sources-reference.md:8-9`, `~/pkm/homelab media management.md:33-35`. "LibriBox" in S2 is read as LibriVox. The only PKM hit for "Richmond" is Richmond Alake, an agent-memory architecture video, unrelated to books; no audiobook-specific Richmond note was found.
- L4: Scout evidence (session 01a1fe12). Free metadata SSOT: Internet Archive metadata API (runtime, licenseurl, files_count, item_size, torrent filename), OpenLibrary OLID/`ia` IDs, LibriVox catalog; Audnexus is free but ASIN-bound and therefore not a title resolver. Prowlarr has `https://github.com/Prowlarr/Indexers/blob/master/definitions/v11/internetarchive.yml` (public, `links: https://archive.org/`, last commit 2025-08-24 migration-only, query requires `format:("Archive BitTorrent")`); LibriVox has no own definition and is reached through the IA binding; no ratio obligation (`downloadvolumefactor: 0`). Test artefact candidate: `legendsjewsvol4_1705_librivox` — The Legends of the Jews Vol. 4 (Louis Ginzberg), 13:16:23, 173 files, 2,721,013,569 bytes, 2 M4B + 25 sections, CC PDM 1.0, torrent `legendsjewsvol4_1705_librivox_archive.torrent`; explicitly NOT Scholem. Exact Scholem `Major Trends` audiobook does not exist in checked free catalogs; only ebook/scan.
- L5: The hardened Soulseek bridge is deliberately out of this lane (different transport, Audible-derived discovery). It remains a separate experiment; this lane is Prowlarr + qBit + ABS.
- L6: G4 stays OPEN until the operator ticks a row; T3 names the artefact but never ticks on the operator's behalf.
- L7: T1 evidence: `odd/free-audiobook-torrent-lane/handoff/t1-lane.md` — worktree created off `forgejo/main 19ffd5b7a`; `check-odd-plan` PASS 1/0, `check-doc-links` 0 findings, `git diff --check` exit 0. Empty stray sibling directory left in place pending operator decision on deletion.
- L8: T2 evidence: `odd/free-audiobook-torrent-lane/handoff/t2-metadata-ssot.md` — two primary-source scouts (Open Library dumps/crosswalk; IA metadata + BookBrainz record shape). Allowlist/denylist and normalised record fixed in `docs/research/free-audiobook-metadata-ssot.md`. BB-689 narrator gap confirmed Open; M4B-vs-MP3 ingest contract handed to T4.
- L9: T3 evidence: `odd/free-audiobook-torrent-lane/handoff/t3-provider-gates.md` — Internet Archive passes G1/G2/G5 and has no seed obligation; G4 named with `legendsjewsvol4_1705_librivox` (PDM 1.0). Generalist trackers excluded by the free/public-domain constraint; MAM excluded by ratio + VPN-parity. Row NOT ticked; no CNP derived.
- L10: T4 evidence: `odd/free-audiobook-torrent-lane/handoff/t4-import-writer.md` — MP3 set chosen as the ABS ingest contract (764,651,571 B / 47783 s); M4B alternative deferred. Whole-claim mount without `subPath`, hardlink-only, fail-closed collisions, no tag rewrite. Risk items 1 and 3 assigned to the T6 verifier.
- L11: T5 evidence: `odd/free-audiobook-torrent-lane/handoff/t5-metadata-ingester.md` — RED 7 failures before implementation, GREEN 7 OK after; parent re-ran tests, `py_compile` and `bash -n` green. Three new files only; no network imports.
- L12: Independent verifier returned FINDINGS, so T6 does not PASS yet. Blockers: (a) no audio-byte import writer implementation; (b) provenance `captured_at`/`source_sha256` absent from the ingester output; (c) design called the importer sole owner of the `audiobooks` subtree while `apps/media/audiobookshelf/base/helm-release.yaml` declares that subtree producer-owned with ABS RW for sidecar/progress/cover cache only. Advisory: Oxford-comma narrator split. T8 opened; design already amended to the audio-byte-level writer contract.
- L13: T8 evidence: `odd/free-audiobook-torrent-lane/handoff/t8-verifier-remediation.md` — 10 metadata tests + 12 import tests GREEN after RED; parent re-ran both suites, `py_compile` and `bash -n` green. Verifier blockers B1 and B2 addressed; re-verification required before T6 can close.
- L14: T6 evidence: `odd/free-audiobook-torrent-lane/handoff/t6-verification.md` — independent re-verification PASS; durable provenance-flow test added and GREEN (10+12+1). k3d explicitly N/A (no manifests/CNP/Flux/SOPS in this slice; L2-L3 local). G4 operator tick still pending.
