# Free audiobook metadata SSOT — Internet Archive + LibriVox + Open Library

Status: Active design for `feat/free-audiobook-torrent-lane`.
Scope: metadata sources and the normalised record for the free torrent lane. No bytes, no cluster manifests, no provider ticking.

## 1. Decision

The free lane uses **Internet Archive metadata as the byte-side SSOT**, **Open Library as the bibliographic SSOT**, **LibriVox catalog as the audiobook-specific catalog**, **Wikidata and BookBrainz as canonical identity crosswalks**. All are free, keyless or dump-based, and require no purchase.

This replaces Audible/Audnexus for this lane. Audnexus is free but ASIN-bound (`/books/{ASIN}`), so it cannot resolve a title without a paid retailer catalog and is excluded.

For S5, no exact free/torrent audiobook of Gershom Scholem's *Major Trends in Jewish Mysticism* exists in the checked catalogs: only ebook/scan editions. The named G4 artefact (*The Legends of the Jews, Volume 4*, Louis Ginzberg) is a **substitute**, not a fulfilment of S5, and remains unticked until the operator accepts it.

## 2. Allowlist / denylist

| Source | Access mode | Role | Verdict |
|---|---|---|---|
| Internet Archive metadata API (`https://archive.org/metadata/<id>`) | keyless JSON | byte-side SSOT: runtime, files, sizes, torrent name/BTIH, license | ALLOW |
| LibriVox catalog (`https://librivox.org/`) | keyless pages/RSS | audiobook catalog, reader names, torrent link | ALLOW |
| Open Library dumps (`https://openlibrary.org/data`) | monthly TSV dumps | bibliographic identity: OLID, ISBN, work/edition/authors | ALLOW (bulk only from dumps) |
| Open Library live API | 1 req/s, 3 req/s with User-Agent | punctual human-triggered lookup only | ALLOW (never bulk) |
| Wikidata | weekly JSON dump / API | canonical QID, author/work identity | ALLOW |
| BookBrainz | API + Postgres dump | BBID crosswalk, edition/author identity | ALLOW (identity only, no narrator) |
| BNE, LoC, BNMM, DOAB | SPARQL/SRU/Z39.50/OAI | institutional fallback (ES/AR/OA) | ALLOW, lower priority |
| Audible, Apple Books/iTunes, Google Play/Books, Kobo | retailer catalogs | none | DENY by operator policy |
| Goodreads, Amazon, denied acquisition corpora | tracking / unclear provenance | none | DENY (See XREF-003 in docs/research/external-research-index.md) |
| DILVE, ISBNdb, paid tiers | paid | none | DENY by no-payment constraint |

Evidence: PKM reference `book-metadata-sources-reference.md` (Open Library ALLOW first, Google Books DENY by policy 2026-11-17); `docs/research/audiobook-engine-curation.md:71-74`.

## 3. Normalised record

Fixture: `legendsjewsvol4_1705_librivox` — *The Legends of the Jews, Volume 4*, Louis Ginzberg. Values observed directly in the IA metadata API.

| Field | Fixture value | Source |
|---|---|---|
| `source` | `archive.org` | constant |
| `source_id` | `legendsjewsvol4_1705_librivox` | `$.metadata.identifier` |
| `title` | `The Legends of the Jews, Volume 4` | `$.metadata.title` |
| `author` | `Louis Ginzberg` | `$.metadata.creator` |
| `narrators` | `["Jim Locke","Mark Chulsky","Scarlett Martin"]` | parsed from `$.metadata.description` ("Read in English by …"); no dedicated IA field |
| `language` | `eng` | `$.metadata.language` |
| `license_url` | `http://creativecommons.org/publicdomain/mark/1.0/` | `$.metadata.licenseurl` |
| `runtime_seconds` | `47783` | parsed from `$.metadata.runtime` = `13:16:23` |
| `audio_bytes` | `764651571` | sum of 25 `$.files[?(@.format=="128Kbps MP3")].size` |
| `audio_file_count` | `25` | count of that filtered set |
| `torrent_name` | `legendsjewsvol4_1705_librivox_archive.torrent` | `Archive BitTorrent` file `.name` |
| `torrent_btih` | `26e88899541a26f868b03cdc9e53f2e658559c30` | same file `.btih` |

`$.files_count` (173) and `$.item_size` (2,721,013,569) include OCR/PDF/derivative files and **must never** be compared to ABS audio totals.

## 4. P7 verification derivation

- Expected duration: sum of the 25 original `128Kbps MP3` `length` values = **47783.39 s** (13:16:23.39), consistent with `metadata.runtime`. Use integer 47783 with sub-second tolerance.
- Expected bytes if ABS ingests MP3s: **764,651,571** bytes across 25 files.
- Expected bytes if ABS ingests the two bundled M4B `Audiobook` files: **384,040,978** bytes (`LegendsJews401-12_librivox.m4b` + `LegendsJews413-25_librivox.m4b`).
- Never sum `VBR MP3`, `Ogg Vorbis` or `64Kbps` duplicates: they are the same audio in other formats and their `length` is an `MM:SS` string.
- T4 chose the MP3 set as the ABS ingest contract; the verifier is configured for 764,651,571 B / 47783 s. The M4B alternative (384,040,978 B) stays a follow-up only if a live probe proves ABS merges both parts into one item.

## 5. Crosswalk (P0 identity)

| Key | Example | Source |
|---|---|---|
| IA identifier | `legendsjewsvol4_1705_librivox` | metadata API |
| OL key | `/works/OL2741734W` (Ginzberg) | Open Library `search.json` |
| QID | `Q30641627` (work), `Q387826` (author) | Wikidata `wbsearchentities` |
| BBID | no match found for this volume | BookBrainz `/search` |

BookBrainz live routes are at the API root (`/search`, `/work/{bbid}`, `/edition/{bbid}`, `/{type}/{bbid}/identifiers`), not under `/v1`; the API root publishes its OpenAPI descriptor. Entities expose `bbid`, `defaultAlias`, `entityType`, `editionFormat` (includes `audiobook`), `authorCredits`, and identifiers such as `Wikidata ID`, `VIAF`, `Goodreads Author ID`, `LibraryThing Author`. It is a **canonical identity graph**, not coverage or audio metadata: ~112k works versus Open Library's ~9.2G editions.

Narrator gap confirmed from primary ticket BB-689: `Add "narrator" Author-Edition relationship`, status **Open / To Do**, created 2022-10-30, updated 2025-02-10. Therefore BB cannot supply narrators; IA `description` or LibriVox remains the only free narrator source.

## 6. Bulk rules and cadence

- Open Library dumps are monthly: `ol_dump_editions_latest.txt.gz` (~9.2G), `ol_dump_works_latest.txt.gz` (~2.9G), `ol_dump_authors_latest.txt.gz` (~0.5G), `ol_dump_ratings_latest.txt.gz` (~5M), `ol_dump_reading-log_latest.txt.gz` (~65M), `ol_dump_wikidata_latest.txt.gz` (~700M, authors only). Ingest cadence for this lane: **quarterly**, not per query.
- TSV layout: `type`, `key`, `revision`, `last_modified`, `JSON`. ISBN and QID live inside the JSON column, not as TSV columns. Use `column2` for the OL key and `column5` for JSON; the upstream DuckDB example says `column4`, which conflicts with its own 5-column layout and is treated as doc drift.
- Live OL API is for human-centred discovery, never bulk: 1 req/s anonymous, 3 req/s with `User-Agent`; no per-book inline backfill.
- Wikidata weekly rotated dump; BookBrainz monthly dump; IA per item on demand; LibriVox catalog as the discovery front door.
- Every accepted row carries provenance: source, source_id, capture date and sha256 of the dump, per `docs/conventions/metadata-enrichment.md` R5.

## 7. Sources

- `https://archive.org/metadata/legendsjewsvol4_1705_librivox`
- `https://librivox.org/the-legends-of-the-jews-volume-4-by-louis-ginzberg/`
- `https://openlibrary.org/developers/dumps`, `https://openlibrary.org/developers/api`, `https://docs.openlibrary.org/developers/misc/searching-data-dumps.md`
- `https://api.bookbrainz.org/` (OpenAPI descriptor published at the API root)
- `https://tickets.metabrainz.org/rest/api/2/issue/BB-689`
- `https://www.wikidata.org/w/api.php?action=wbsearchentities...`
- `docs/research/audiobook-engine-curation.md:71-74`, `docs/conventions/metadata-enrichment.md`
