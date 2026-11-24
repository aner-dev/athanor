# ODD: manga-metadata-enrichment — scouting for PanSofía P0/P1
Status: Active — branch `docs/manga-metadata-enrichment`, stacked on `refine/offrepo-research-index@56e304505`. Read-only research plus one research document; no workload, no live cluster, no push/PR.

## Specs
- S1: "Pero manga Dex API y toda la research que encontraste no es buenísimo para la Metadata Enrichment Phase de manga conectada al PKM y PanSofía del PKM busca eso, creo que es una operación pendiente y ya estamos en el World Tree adecuado. Un scouring que se encargue de la research más óptima sobre manga metadata enrichment, open APIs, diseño de implementación y cómo podíamos quererlo, etc etcétera."
- S2: "lo importante es el 'tracking' de las files y obras. por ejemplo: Estoy leyendo un manga de 150 capítulos. Y lo que importa es que la gente tenga el tracking percentage y números de capítulos por los que voy."
- S3: PanSofía owns P3/P4; library owns P0/P1; one-way flow, no reverse channel. Research must respect `docs/conventions/metadata-enrichment.md`, `docs/conventions/pansofia-state-pipeline.md` and the PKM note contract.

## Tasks
- T1 (S1): scout upstream open APIs — MangaDex, AniList, MangaUpdates, Jikan/MAL, Kitsu — and Komga metadata providers; report identifiers, fields, auth/rate limits, ToS, coverage and spoiler behaviour with URL evidence. Route: explorer.
- T2 (S1,S3): scout PanSofía/PKM side — admission gate, P0/P1 identity and cache, manifest/sha256, no-fabrication, chapter/page anchor convention — and identify exactly what is pending. Route: explorer.
- T3 (S1,S2): author `docs/research/manga-metadata-enrichment.md` + INDEX row with a verdict and a phased implementation design; secondary sources marked `[!]`. Route: worker.
- T4: commit, record SHA, close. Route: parent.

## Log
- L1 (user, verbatim): "Un scouring que se encargue de la research más óptima sobre manga metadata enrichment, open APIs, diseño de implementación y cómo podíamos quererlo, etc etcétera."
- L2 (user, verbatim): "lo importante es el 'tracking' de las files y obras."
- L3 (evidence): MangaDex API exposes chapter metadata and page images, not full text; no canonical text-per-chapter source exists. Tracking and identity do not depend on full text.
- L4 (work unit, 2026-11-24): slice `d85571fd2481fcd775115bd64cebffae52915681` (`docs(research): scout manga metadata enrichment`, 3 files, +235, GPG-signed). Research verdict: MangaDex-first adapter order for identity/crosslinks/chapter metadata; secondary sources marked [!]; no chapter-text dependency; one-way P0/P1 design with no Komga or vault writes. Gates: doc-links 529 files NEW 0 / STALE 0, XREF 18/18/18 PASS, git diff --check 0, banned-literal grep zero. Live fetch, adapter and admission gate remain pending operations. Slice boundary exceeds ~400 authored lines; choose delivery shape when publishing. Parent cleanup must merge first.
- L5 (rebase, 2026-11-24): private rebase onto the current parent branch rewrote the slice to d5d6ad7edf0099d54cc634af3d902f0b4b9e796d; INDEX conflict resolved by keeping the upstream row and reinserting the research row. No shared history rewritten.
