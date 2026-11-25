# ODD: al-vuelo-capture-bridge — lightweight locator + voice to PKM
Status: Active — branch `feat/al-vuelo-capture-bridge`, stacked on `refine/offrepo-research-index@56e304505`. No reader fork, no live cluster, no push/PR, no real vault write in this slice.

## Specs
- S1: "3: dale, ejecutá el ODD del bridge ahora, ambos/todos en paralelo"
- S2: "eso es FUNDAMENTAL en todo el flujo del linux host en general."
- S3: "No debería ser ligero este bridge. Ya que simplemente necesito la feature de highlight. En diferentes colores e integración en el PKM o incluso con Obsidian. En textos. No en mangas o cómics. Ya que como son visuales. Se me hace difícil hacer highlights de eso. O incluso podríamos diseñar una metodología para poder hacer highlights y tomas de notas en cómics. Como por ejemplo Watchmen. Creo que eso sería nombrar la página y decirme idea, nada más."
- S4: "Estoy leyendo un manga de 150 capítulos. Y lo que importa es que la gente tenga el tracking percentage y números de capítulos por los que voy. Y yo literalmente le voy a decir capítulo 15 de One Piece, por ejemplo. Bla bla bla bla. Idea. Y incluso lo puedo hacer en una ventana de Gentle Shell activa. Con el PKM."
- S5: "debería tener la opción de mandar audio... Seleccionar un fragmento, apretar grabar audio y darme feedback y idea, input para integrar el PKM en audio de esa página o fragmento específico."
- S6: one-way only. Reuse the existing transcript pipeline (`docs/conventions/transcript-pipeline.md`, `scripts/spoken-source-curate.py`, `scripts/spoken-pkm-bridge.py`, `mise run podcast:transcribe`). Vault writes require a separate scoped grant; tests must use a fake vault. No reverse channel to the cluster, no Komga fork.

## Tasks
- T1 (S3,S4,S6): define the locator contract (`work_id`, kind `ebook|pdf|comic|manga`, chapter, page, optional fragment, sha256, source of progress) and a Komga read-state adapter using `/api/v1/books/{id}/read-progress` and `/progression`; no annotation API assumed. Route: worker.
- T2 (S2,S5,S6): lightweight `capture` command in Gentle Shell: locator + audio path → existing ASR pipeline → atomic note stub with color metadata, work/author/page, transcript with `[HH:MM:SS]`, sha256 and manifest row. Derived ideas marked `[!]`, never source facts. Route: worker.
- T3 (S3): comic/manga methodology = page + spoken idea, no OCR/vision; color lives in note metadata (Obsidian callouts), not in the reader. Route: worker.
- T4 (S6): tests with a fake vault and fake Komga API: dry-run/check/apply, fail closed on missing locator or unregistered work, no real ~/pkm writes. Route: worker.
- T5 (S1-S5): docs (guide + convention + INDEX row) and testing plan. Route: worker.
- T6: commit, record SHA, close. Route: parent.

## Log
- L1 (user, verbatim): "3: dale, ejecutá el ODD del bridge ahora, ambos/todos en paralelo"
- L2 (user, verbatim): "Estoy leyendo un manga de 150 capítulos. Y lo que importa es que la gente tenga el tracking percentage y números de capítulos por los que voy. Y yo literalmente le voy a decir capítulo 15 de One Piece, por ejemplo. Bla bla bla bla. Idea. Y incluso lo puedo hacer en una ventana de Gentle Shell activa. Con el PKM."
- L3 (user, verbatim): "debería tener la opción de mandar audio, como haga en Gentle Shell. Seleccionar un fragmento, apretar grabar audio y darme feedback y idea, input para integrar el PKM en audio de esa página o fragmento específico."
- L4 (evidence): Komga exposes read progress/positions/metadata but no annotation API; transcript pipeline already implemented with base RTF 0.0798; no off-the-shelf audio-to-fragment binding found in scoped upstream search.
- L5 (work unit, 2026-11-24): slice `0e6108a5bb818340536547fd4c346e152b7fd7fa` (`feat(pkm): add al-vuelo capture bridge`, 12 files, +1681, GPG-signed). Gates before commit: 14/14 offline tests OK, surface checker 8/8 OK, XREF 18/18/18 PASS, doc-links 530 files NEW 0 / STALE 0, git diff --check 0, banned-literal grep zero. One real gate failure was fixed: the guide's `transcript-pipeline.md` relative link now resolves to `../conventions/transcript-pipeline.md`. No live Komga, real vault write, push or PR. Slice boundary exceeds ~400 authored lines; choose delivery shape when publishing. Parent cleanup must merge first.
- L6 (rebase, 2026-11-24): private rebase onto the current parent branch rewrote the slice to 9a9f076fb7e693507dbc3ef46a8c14ea14b8c4a8; INDEX conflict resolved by keeping the upstream row and reinserting the al-vuelo row. No shared history rewritten.
