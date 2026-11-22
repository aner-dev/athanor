# ADR-130: Two representations per work: archival object vs working reflowable

- **Status:** Accepted
- **Date:** 2026-11-17
- **Deciders:** Aner
- **Technical Domain:** literature realm — text formats, storage roles

## Context

The literature realm has no rung in the arr-stack ladder — there is no `L3c`
in `docs/guides/arr-stack-standards.md` — and the format question has to be
answered before any rung can be: what a *text* is for reading, for listening
and for machine ingestion. That analysis now has exactly one home,
[`docs/research/text-formats.md`](../research/text-formats.md) (the format
SSOT), and this record cites it by section instead of restating it. A second
copy of the analysis would drift from the first, which is the failure the
SSOT exists to prevent.

Three format facts force the shape of the decision, and all three are
intrinsic to the formats themselves:

- **Reflow belongs to the layout model, not to the application.** EPUB
  reading systems MUST support reflowable layouts and MUST assume
  `reflowable` when the package document declares nothing, while a
  pre-paginated layout MUST render exactly one page per spine item
  ([`text-formats.md`](../research/text-formats.md) §2). A reader cannot add
  reflow to a fixed page; it re-lays out the page, which produces a
  different object.
- **Extractability follows provenance and layout, never the extension.**
  EPUB text is markup — nodes of an XHTML document; PDF text is
  reconstructed from positioned glyphs, with words and lines decided by a
  tolerance parameter, and a scanned PDF carries no text layer at all
  (§1, §3, §4).
- **Pagination is asymmetric.** The fixed page is the only citable address
  among the formats the SSOT covers, and the reflowable cannot have it: the
  reading system applies dynamic pagination at render time, so "p. 199" is
  not an address that survives a device or a font-size change (§2, §5).

Neither column wins, which is exactly why the answer cannot be a single
format. The decision below is justified on format-intrinsic grounds only; a
health, sleep or longevity protocol is not its harness
(`odd/tasks/literature-realm.md` S4).

No literature workload is deployed by the slice that produced this record
(T5 of `odd/tasks/literature-realm.md`; the deployment slice is
`pilot/chaptarr`), so this record governs the shape authoring follows until
an acquisition surface and a reader exist.

## Decision

**Every work is held as up to two objects — an *archival/attestation* object,
as acquired and immutable, carrying stable pagination, and a
*working/ingestion* object, derived, reflowable, disposable and
re-generable — and each object's format is a role decision, never an
extension preference.**

### 1. Two roles, not two preferences

The archival object *is* the attestation: what was acquired, byte for byte,
and the only object that can answer "what do we actually hold". The working
object is a derivative whose whole justification is that it can be thrown
away. The role table, the per-format verdicts and the asymmetry between them
are in [`text-formats.md`](../research/text-formats.md) §5 and §7; this
record adopts that doctrine and does not re-argue it.

"Up to two" is load-bearing: a work that exists in only one format is
recorded as such, never "fixed" by manufacturing the missing object (§7).

### 2. Citations address the archival object

Quotations, page locators and bibliographic addresses point at the archival
object, because that is the only object whose pagination is stable across
devices, font sizes and years. The working object is cited by chapter or
section — the substitute a citation standard prescribes for a source without
stable pages (§5).

### 3. Format is decided at selection, never at conversion

Deriving a working object from an archival one is cheap; rebuilding an
archival object from a working one is impossible in practice. Conversion is
lossy by design and one-directional, links and tables of contents are not
carried, and the converter itself ranks PDF last among its inputs — behind
plain text (§6). A scanned input converts to page images because the
converter performs no OCR; reaching text from a scan is an explicit OCR
decision per document, not an import step (§4, §6).

Therefore the format a work is held in is settled when the object is
selected, accepted or imported. A conversion after the fact cannot rescue a
bad selection; it can only degrade a good one (§6).

### 4. The justification is format-intrinsic

1. The layout model decides reflow and text-to-speech; that is negotiated by
   choosing a different object, not by changing software (§2).
2. The fixed page is the only citable address these formats have, and
   re-laying out the page destroys it (§5).
3. Conversion is lossy and one-directional in practice (§6).
4. Extraction quality is a function of provenance, not of later effort: a
   scan does not become born-digital (§3, §4).

### 5. Non-goals

- **No acquisition source is blessed, ranked, or commented on, and no
  statement is made about its legality.** Source architecture is a separate
  feature (`odd/tasks/literature-realm.md` S7) and the format SSOT declares
  legality out of scope (§10). This record says what to keep, not where to
  get it.
- **It does not create the arr-stack literature rung.** `L3c` in
  `docs/guides/arr-stack-standards.md` and the topology entry in
  `docs/guides/arr-stack-topology.md` are the deployment slice's to decide.
- **It does not change how comics, manga or games are stored.** CBZ/CBR is a
  fixed sequence of images in its own lane
  ([`manga-comics-lane.md`](../research/manga-comics-lane.md), `text-formats.md`
  §8) and the games leg is governed by
  `ADR-128` (games leg; out-of-tree in this checkout).
- **It decides no volume, backup class or chart vehicle**, and deploys
  nothing.

## Consequences

### Positive

- **Selection carries the decision, so the decision is still available where
  it matters.** The importer already weights by file type — PDF below EPUB,
  AZW3 and MOBI (`text-formats.md` §9) — so the doctrine ratifies a
  selection-time lever that exists rather than inventing a post-processing
  step.
- **Both objects are kept**, and neither is a copy of the other's role: the
  archival object preserves visual fidelity and page identity, the working
  object preserves readability, reflow, text-to-speech and clean text for
  extraction and embeddings (§5, §7).
- **Citations stay valid without a citation convention of our own** — the
  address is a property of the archival object, not a rule the reader must
  remember (§5).

### Negative / trade-offs

- **Two objects per work cost bytes and a dedupe obligation.** Identity has
  to hang off the archival object's hash, because the derived object's hash
  only traces a derivative; the working object is regenerable and may be
  pruned (see Risks).
- **Selection quality becomes a recorded property, not a private regret.**
  Choosing a scan when a born-digital edition exists is now a defect visible
  at acquisition time, with no later conversion step to hide it (§6, §9).
- **The derived object can drift.** Nothing in this record makes the working
  object faithful; it is a disposable reading surface, and §7 already lists
  what it cannot do.

### Corollary

A reflowable working object means a work can be read at a chosen font size
without re-laying it out by hand, so a screen-free or low-light reading path
is available as an effect of the reflow requirement — a corollary, not the
premise (S4).

### Risks

- **OCR tooling is absent on the host.** `ocrmypdf` is not installed and a
  pre-pass is `pdftoppm` + `tesseract` in two steps (`text-formats.md` §4,
  §10), so a scanned archival object has no working path until that is
  tooled. The doctrine is unaffected; the pipeline is.
- **One input assumption is unverified:** whether the acquisition surface
  exposes a file-type filter is UNVERIFIED (`text-formats.md` §9). If it does
  not, the doctrine still holds — record the format that arrived, derive the
  working object immediately; only the margin at selection shrinks.
- **No measurement of the derived object's cost exists on this host**, so
  "two objects are affordable" is an argument, not a benchmark.

## Related ADRs

- [ADR-121](121-audiobook-engine-choice.md) — audiobooks stay with
  Audiobookshelf; this record governs the text objects, not the audio engine.
- `ADR-128` (games leg; out-of-tree in this checkout) — the comics/manga and
  games storage lanes are untouched by this record.
- [ADR-114](114-arr-stack-media-storage.md) — both objects live on the
  existing single `/data` volume; this record adds no claim and no split.
- [ADR-113](113-chart-vehicle-default.md) — chart vehicle for a future
  reader, decided in the deployment slice, not here.

## References

- [`docs/research/text-formats.md`](../research/text-formats.md) — the format
  SSOT: §2 reflow obligations, §3 glyph vs markup, §4 OCR boundary, §5
  pagination asymmetry, §6 conversion reality, §7 the doctrine, §9 selection,
  §10 out of scope.
- `odd/tasks/literature-realm.md` — S2 (format SSOT), S3 (two roles), S4
  (justification must be format-intrinsic), S7 (acquisition is another
  feature), L3 and L5 (evidence).
- [`docs/research/manga-comics-lane.md`](../research/manga-comics-lane.md) —
  the image-sequence lane this record leaves alone.
- `docs/guides/arr-stack-standards.md` — the ladder this record does not
  extend.
