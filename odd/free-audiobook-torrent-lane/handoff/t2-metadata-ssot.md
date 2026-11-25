# T2 handoff — free metadata SSOT

- Design doc: `docs/research/free-audiobook-metadata-ssot.md`
- Decision: IA metadata = byte-side SSOT; Open Library = bibliographic SSOT; LibriVox = audiobook catalog; Wikidata + BookBrainz = identity crosswalk.
- Denied: Audible, Apple/iTunes, Google Play/Books, Kobo, Goodreads, Amazon, denied acquisition corpora and all paid tiers (See XREF-016 in docs/research/external-research-index.md).
- Fixture: `legendsjewsvol4_1705_librivox`; runtime 47783 s, MP3 audio 764,651,571 B / 25 files, M4B audio 384,040,978 B, license PDM 1.0.
- BookBrainz is canonical identity only; narrator gap BB-689 is Open.
- T4 resolved the handed-off choice: MP3 set is the ABS ingest contract; the verifier is configured for 764,651,571 B / 47783 s. M4B stays a live-probe follow-up.
- No provider ticked; no cluster access; no credentials.
