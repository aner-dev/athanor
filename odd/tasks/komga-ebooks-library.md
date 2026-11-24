# ODD: komga-ebooks-library — third RO library for ebooks
Status: Active — branch `feat/komga-ebooks-library`, stacked on `refine/offrepo-research-index@56e304505` (parent cleanup must land first). No live cluster, no push, no PR. No new workload.

## Specs
- S1: "O sea que Conga es objetivamente superior también para EBUX, teniendo en cuenta Metadata Enrichment, UI personalization, management, etc. ¿Verdad? y si es así, tenemos toda la data final para crear los ODD y ejecutarlos en paralelo ahora con sub-agentes? si es así, ejecutá!"
- S2: "¿Verdad?" — answered NO: Komga wins on integration/cost, not on feature superiority. This slice adds capability without a second reader.
- S3: `arr-stack-topology.md:77` — “Todavía no hay consumer… el día que exista uno entra como consumer `subPath` + `readOnly: true`, igual que Navidrome/Komga.”
- S4: ADR-130 — PDF and EPUB are two representations of one work, not conversions; EPUB is the working representation, PDF archival.
- S5: reuse existing `apps/media/komga/**`; add `media/books/ebooks` as a third RO library, update backup membership and docs; no CNP/HTTPRoute change unless the existing shape requires it.

## Tasks
- T1 (S3,S4,S5): read `apps/media/komga/**` and skill `storage`; add the new RO subPath/library to Komga config without splitting the existing compose volume entry (TIL `2026-11-17-komga-double-volume-entry`). Route: worker.
- T2 (S3,S5): production wiring, RecurringJob backup membership, `docs/guides/arr-stack-topology.md` and Komga README update. Route: worker.
- T3 (S4,S5): `odd/komga-ebooks-library/testing-plan.md` + local gates (kustomize, kubeconform, CNP preflight if touched, no secret material). Route: worker.
- T4 (S1,S2): record the corrected verdict and the deferred-Kavita decision in the feature Log. Route: parent.
- T5 (S1-S5): commit the slice on this lane, record SHA, close. Route: parent.

## Log
- L1 (user, verbatim): "O sea que Conga es objetivamente superior también para EBUX, teniendo en cuenta Metadata Enrichment, UI personalization, management, etc. ¿Verdad? y si es así, tenemos toda la data final para crear los ODD y ejecutarlos en paralelo ahora con sub-agentes? si es así, ejecutá!"
- L2 (correction): Komga is not objectively superior; Kavita has richer EPUB annotations/metadata. Komga is chosen because it is already deployed, MIT, supports EPUB/PDF/CBZ/CBR and avoids a pre-1.0 paid-metadata service.
- L3 (evidence): Komga EPUB web reader exists since 1.8.0 (2023-11); upstream describes Komga as media server for comics/manga/BDs/magazines/eBooks with OPDS, Kobo and KOReader sync.
