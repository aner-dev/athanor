# ADR-133: Acquisition Writers and Read-Only Readers Are Domain Subsystems

## Status

Accepted

- **Date:** 2026-11-20
- **Deciders:** Aner
- **Technical Domain:** arr-stack / media architecture
- **Related ADRs:** [ADR-113](113-chart-vehicle-default.md), [ADR-114](114-arr-stack-media-storage.md), [ADR-121](121-audiobook-engine-choice.md), [ADR-129](129-arr-stack-games-leg.md), [ADR-130](130-two-representations-per-work.md), [ADR-131](131-longhorn-lifecycle-classes.md), [ADR-139](139-games-leg-retirement.md)

## Context

The arr-stack now has several content domains on one platform: movies and TV, music, comics, manga, games, literature, and audiobooks. Those domains share the qBittorrent/proxy plane, the single `qbittorrent-data` claim, the provider-admission process, and the RO-consumer mount pattern. They do not share format semantics, matchers, metadata models, or reader decisions.

Recent work made the boundary visible:

- Komga is the comics/manga reader and consumes `media/comics` and `media/manga` read-only. Acquisition is a separate concern; Mylar3 is now deployed for comics, and manga acquisition remains undecided between Torznab/qBit-capable candidates.
- Chaptarr is an import-only literature manager: it owns identity and organization for `media/books`, has no OPDS surface, and no book reader has been chosen.
- Games use a DAT-first acquisition writer with RomM as a RO reader (ADR-129); audiobooks have their own RW engine exception (ADR-121); text works have archival and working representation roles (ADR-130).
- Existing ADRs decide storage class, chart vehicle, lifecycle classes, and format roles, but none of them states the general writer/reader boundary across domains. The rule currently lives only in guides such as `docs/guides/arr-stack-standards.md` and `docs/guides/arr-stack-topology.md`.

The risk is two-sided. A single unified “content acquisition” subsystem would erase domain-specific matchers, format roles, and reader decisions. Fully independent stacks would duplicate the shared storage, CNP, identity, and provider gates. This record decides the boundary, not the products that fill it.

## Decision Drivers

- Preserve one filesystem and hardlink-safe ingest contract without collapsing domains into one app.
- Keep readers from becoming writers by construction.
- Allow domain-local evolution: CBZ/OCR/manga identity versus EPUB/PDF reflow and citation, ISBN/OLID versus MangaUpdates/ComicVine, and different reader choices.
- Reuse the platform contract: single `/data`, RO `subPath` consumers, separate `/config`, namespace-prefixed CNP lanes, proxy-first egress, one provider gate.
- Respect existing ADR exceptions instead of re-deciding them.

## Considered Options

### 1. One unified content-acquisition subsystem

Rejected. It would require one identity model and one metadata writer across comics, manga, literature, games, and audiobooks. That contradicts ADR-130's format-role separation, ADR-129's DAT-first games lane, and ADR-121's audiobook engine choice.

### 2. Fully decoupled per-domain stacks

Rejected. Each domain would re-solve storage, backup membership, CNP egress, proxy routing, provider admission, and identity at the vault boundary. This invites drift and duplicate writers on the same claim.

### 3. Domain subsystems over shared platform invariants

Accepted. Each domain owns its acquisition/writer subsystem and reader choice; the platform owns the invariants that must not drift. This is the existing repository pattern, made explicit.

## Decision

1. **Acquisition subsystems are the sole writers of their domain's library subtree.** A writer owns the bytes under its declared root, for example `media/comics`, `media/manga`, `media/books`, or `media/games`. It may import, rename, tag, or organize only inside that authority.

2. **Reader subsystems are read-only consumers.** Readers mount the library through read-only `subPath` mounts and do not acquire, rename, rewrite, or tag library objects. Komga's current comics/manga wiring is the reference mold. A future literature reader must follow it.

3. **Metadata ownership is declared, never implied by reading.** If a metadata tool writes into a library object — for example `ComicInfo.xml` inside a CBZ — it becomes a writer and must be named as the exclusive owner of that object or field before enablement. Keeping `ENABLE_META=false` in a reader-side-adjacent acquisition app is the default until such a decision exists.

4. **Format roles, matchers, OCR/reflow rules, quality profiles, and app selection remain domain-local.** Manga identity, text-work representation roles, games DAT identity, and audiobook engine selection are not centralized by this ADR.

5. **The following invariants are platform-wide:** one shared filesystem for hardlink-safe ingest; writers mount the whole claim at `/data` without `subPath`; readers use RO `subPath`; `568:568` ownership with separate `/config`; namespace-prefixed, enumerated CNP lanes with proxy-first egress; one provider-admission gate; lifecycle-class backup membership; identity-not-path semantics at the vault boundary.

6. **Provider and VPN gates are process gates, not architecture coupling.** Enabling a provider or flipping qBittorrent to active does not authorize cross-domain reuse of an app, a matcher, or a metadata writer.

7. **Existing named exceptions stay live.** ADR-121 governs audiobook RW behavior; ADR-129 governs the games DAT writer and RomM RO reader; ADR-130 governs archival/working text objects and explicitly leaves comics/manga image storage alone. This ADR adds a general boundary and does not supersede them.

## Consequences

### Positive

- Writer authority is explicit per library subtree, reducing the chance of two tools rewriting the same object.
- Readers remain replaceable because they hold no library-write responsibility.
- The shared platform contract can be validated once without forcing a shared product per domain.
- Domain-local evolution remains possible: a manga-specific identity engine does not perturb literature or games.
- Future decisions have a place to attach: app selection, provider choice, and metadata writers can be decided narrowly without re-opening storage or reader topology.

### Negative / Trade-offs

- More workloads and envelopes: one acquisition writer per active domain, plus per-domain metadata tools where justified.
- Every new domain must declare its writer, reader, and metadata ownership; silence is not authority.
- This ADR does not pick Tankarr, Librarr, or any other product, so an implementation slice still needs a title-level pilot before manga acquisition is chosen.
- Cross-domain tooling that wants to operate on several libraries must declare each domain's writer boundary instead of assuming a global write path.

## Non-Goals

- No acquisition product selection, including Tankarr versus Librarr.
- No provider, tracker, indexer, or VPN authorization.
- No storage class, backup job, chart-vehicle, namespace, or route change.
- No change to ADR-113, ADR-114, ADR-121, ADR-129, ADR-130, or ADR-131.
- No deployment authorization for any future reader or acquisition app.

## Related ADRs

- **ADR-113** decides the chart vehicle; this ADR does not.
- **ADR-114** owns the single shared `/data` storage decision.
- **ADR-121** is the audiobook RW exception and engine decision.
- **ADR-129** is the games DAT writer / RomM RO reader precedent.
- **ADR-130** owns format roles and leaves comics/manga image storage untouched.
- **ADR-131** owns lifecycle-class backup membership.
- **ADR-139** partially supersedes §7 only (the games DAT writer / read-only
  reader example): that leg is retired and personal media is ingested locally.
  This ADR stays `Accepted`; the Decision above and all other sections keep
  their general authority.

## References

- `docs/guides/arr-stack-topology.md` — SSOT layout and mount contract.
- `docs/guides/arr-stack-standards.md` — L0 invariants and provider gate.
- `docs/research/text-formats.md` — format-role analysis for text works.
- `docs/research/manga-comics-lane.md` — comics/manga reader and phase-2 acquisition verdicts.
