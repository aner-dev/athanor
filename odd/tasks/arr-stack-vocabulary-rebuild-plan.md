# Arr-stack vocabulary + rebuild-from-scratch plan
Branch: feat/arr-stack-videogames. Delivery strategy: ask-on-risk. Test runner: `bash scripts/check-doc-links.sh docs/guides` + `bash scripts/check-vocabulary.sh`.

## Specs

S1 — “Crear un R Stack Vocabulary MD Markdown File Reference. Y me enseñan.”
Acceptance: a reader-facing guide under `docs/guides/` that maps each arr-stack term to its canonical definition in `docs/conventions/ubiquitous-language.md` and explains its functional role; `ubiquitous-language.md` remains the single source of truth (no second registry). Missing canonical terms (`DAT`, `Torznab`, `Newznab`) are added to the glossary with the existing Pocock schema.

S2 — “Dijiste que no existe un sonarr de juegos. Pero están ROMARR y GAMARR. ¿Esos proyectos no están relacionados? Y si no están relacionados y tampoco existe. No acabamos de encontrar un gap en el R stack que es con todo este intent arquitectural y planeamiento óptimo. Relativamente fácil o straightforward de diseñar e implementar. Respondeme eso que es importante.”
Acceptance: the plan document records, with path:line evidence, what ROMarr/Gamarr are, that the games `*arr` gap is already documented, and which blockers make it non-straightforward. No new claim without evidence.

S3 — “Es muy importante el dat se aplica antes de publicar. Parece bastante ordenado el orden que propones. Y el por qué no sirve filtrar por categoría del índice es algo también relevante. ¿Existe una referencia de eso? Si no existe, que ala es muy relevante. Para mapear y estructurizar la funcionality del DAT. Como sujeto u objeto decoupled y independiente del subsistema del r stack.”
Acceptance: a section in the plan document stating the byte→DAT→promote order, the category-mapping failure, that no standalone DAT reference exists, and modelling DAT as a decoupled subject with evidence.

S4 — “Con 1, 2 y 3 puntos que te mencioné. ¿Podés empezar el explore multi scaving si es necesario? Y análisis y creación del plan de el punto 5 que mencionaste, de cómo reconstruirlo desde cero.”
Acceptance: three read-only scouts were run; a `docs/guides/arr-stack-rebuild-from-scratch.md` plan with the eight layers, exact local validation commands, and pointers to existing docs instead of invented content.

S5 — “puedes comparar esta estructural con el R Stack de Music de Navitron, Soul Seek y demás, y el de Shellyfing y media películas y series, ya que quizás todo este subsistema o sistema del R Stack y Steps que estás mencionando, específicamente la Markdown Table del punto 1 de adquisición, integridad, integridad, biblioteca, reader, metadata, ejecución, estado. Todos esos puntos ordenados deben quizás ser variables agnósticas a cualquier subsistema, ya sea de música, películas, videojuegos, libros, etcétera, del R Stack.”
Acceptance: the plan document includes a games/music/movies comparison table and an explicit invariant-vs-variable analysis of the five-layer model.

## Tasks

- T1 (S1) — Add missing canonical terms to `docs/conventions/ubiquitous-language.md` and create the pointer/teaching guide `docs/guides/arr-stack-vocabulary.md`, linked from `docs/guides/arr-stack-standards.md`. Route: inline parent. Status: done. Commit: `37cd95b1`.
- T2 (S2-S3,S5) — Create `docs/guides/arr-stack-rebuild-from-scratch.md` with the eight-layer rebuild recipe, ROMarr/Gamarr gap verdict, DAT decoupling section and cross-lane comparison. Route: inline parent. Status: done. Commit: `37cd95b1`.
- T3 (S1-S5) — Run offline doc/vocabulary checks and record observed verdicts. Route: inline parent. Status: done. Result: `bash scripts/check-doc-links.sh docs/guides` PASS (125 files, 0 NEW, 0 stale); `bash scripts/check-vocabulary.sh` PASS (0 NEW forbidden aliases); manual glossary-anchor check 15/15 resolve. Commit: n/a.

## Log

L1 (user request, verbatim): “Crear un R Stack Vocabulary MD Markdown File Reference. Y me enseñan.

2:  Dijiste que no existe un sonarr de juegos. Pero están ROMARR y GAMARR. ¿Esos proyectos no están relacionados? Y si no están relacionados y tampoco existe. No acabamos de encontrar un gap en el R stack que es con todo este intent arquitectural y planeamiento óptimo. Relativamente fácil o straightforward de diseñar e implementar. Respondeme eso que es importante.

3: Es muy importante el dat se aplica antes de publicar. Parece bastante ordenado el orden que propones. Y el por qué no sirve filtrar por categoría del índice es algo también relevante. ¿Existe una referencia de eso? Si no existe, que ala es muy relevante. Para mapear y estructurizar la funcionality del DAT. Como sujeto u objeto decoupled y independiente del subsistema del r stack.

4: Con 1, 2 y 3 puntos que te mencioné. ¿Podés empezar el explore multi scaving si es necesario? Y análisis y creación del plan de el punto 5 que mencionaste, de cómo reconstruirlo desde cero. Creo que tenemos bastante información curada para hacer eso. Parece straightforward. Y finalmente, puedes comparar esta estructural con el R Stack de Music de Navitron, Soul Seek y demás, y el de Shellyfing y media películas y series, ya que quizás todo este subsistema o sistema del R Stack y Steps que estás mencionando, específicamente la Markdown Table del punto 1 de adquisición, integridad, integridad, biblioteca, reader, metadata, ejecución, estado. Todos esos puntos ordenados deben quizás ser variables agnósticas a cualquier subsistema, ya sea de música, películas, videojuegos, libros, etcétera, del R Stack. Esto es un razonamiento muy extenso y arquitectural, así que necesito un deep thinking de tu parte.”

L2: three parallel read-only scouts (ROMarr/Gamarr gap, DAT+cross-lane layers, vocabulary placement) returned path:line evidence; one inline spot check verified the glossary SSOT rule, the games-gap line, Gamarr `replicas: 0`, and the doc-link scripts. Key verdicts: the games `*arr` gap is already recorded at `docs/research/videogames-lane.md:67,85-86`; ROMarr is a reference/config-as-code app and Gamarr is wired at replicas 0, neither a deployed Sonarr-equivalent; no standalone DAT reference exists; `docs/conventions/ubiquitous-language.md:3-5` forbids a second term registry, so the new guide is a pointer, not a definitions file.

L4 (delivery): slice boundary recorded at `37cd95b1` (5 files, 234 insertions). Strategy: `ask-on-risk`; no push or PR was requested. The branch already carries 31,346 authored changed lines in 395 commits since `main`, so publishing would need a chained-PR decision later.

L3 (verification): first offline pass found 12 dead-path references and one forbidden alias quoted literally in the new plan; fixed by using full in-repo paths, `upstream:` escape hatch for other worktrees, and paraphrasing the alias. Second pass PASS. Manual anchor check caught two wrong anchors (`library-manager`, `metadata-enrichment`); both fixed and rechecked 15/15.
