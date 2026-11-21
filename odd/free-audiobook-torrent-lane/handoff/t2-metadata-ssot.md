# T2 handoff — free metadata SSOT

- Design doc: `docs/research/free-audiobook-metadata-ssot.md`
- Decision: IA metadata = byte-side SSOT; Open Library = bibliographic SSOT; LibriVox = audiobook catalog; Wikidata + BookBrainz = identity crosswalk.
- Denied: Audible, Apple/iTunes, Google Play/Books, Kobo, Goodreads, Amazon, Anna's Archive, Z-Library, all paid tiers.
- Fixture: `legendsjewsvol4_1705_librivox`; runtime 47783 s, MP3 audio 764,651,571 B / 25 files, M4B audio 384,040,978 B, license PDM 1.0.
- BookBrainz is canonical identity only; narrator gap BB-689 is Open.
- Open item handed to T4: choose MP3-set vs M4B-set as the ABS ingest contract; the verifier must be configured accordingly.
- No provider ticked; no cluster access; no credentials.
