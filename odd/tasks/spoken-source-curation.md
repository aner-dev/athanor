# ODD: spoken-source-curation — transcripto crudo → evidencia → notas atómicas

Status: Active (Date: 2026-11-23)
Branch `feat/spoken-source-curation` (worktree `homelab.feat-spoken-source-curation`)
Lane: live
Risk: item 3 (PKM note contracts and retrieval surface), item 5 (host vault writes); parent-owned verification before PR

Header: add the missing processing layer between raw audio transcripts and agent lookup. The raw transcript remains immutable source material; curated snippets and atomic notes become the primary retrieval surface. No Qdrant/RAG in this slice.

## Specs

- **S1:** "Ok, entonces propondrías que antes de hacer el lookup de la gente sobre la nota, es decir, de terminar el pipeline y empezar a estudiar el contenido, deberíamos añadir una capa de procesamiento para una creación de nota atómica, información curada y demás variables o steps de processing. Eso sería objetivamente superior. Si es así, hagámoslo. Pero explícame bien el plan. Y hacerlo analizando el MetaLearning y PKM Intent Learning Approach."
- **S2:** "entonces podemos decir que el podcast de Shawn Ryan ya fue completamente convertido en una markdown MD file atómica que los agentes pueden scrapear o hacer look up y darme toda la información curada y sintética de esa file, es decir el core intent del PKM en este transcription audio workflow está done y testeado?"
- **S3:** "tengo un 'raw/' directory approach en el pkm, con el intent de: Más aún ahora que estoy usando Gentle Voice y hablando literalmente en el prompt de la gente, estoy pudiendo integrar en mi base de conocimiento mis propias perspectivas personales de la forma más limpia posible"
- **S4:** "el intent de ese RA slash directory fue preservar toda la data generada por mí y no conexiones de wikilinks hechas por el agente, por ejemplo, en su forma pura, como una materia prima pura. Alchemy reference."
- **S5:** "RAG: vector databse, qudrant DB engine, k8s enveloping maybe or not, etc etc."
- **S6:** "no sé si Rack es muy superior o simplemente Engram, y Markdown Files plus Gentle Shell Harness es muy superior."
- **S7:** "un audiolibro, por ejemplo, de 7 horas y media que quizás represente un libro de 400 páginas. ¿Cómo se relaciona eso con esta integración de todo este workflow que venimos hablando?"
- **S8:** "Analizar esto deply y obviamente tirar multi scouring research si es necesario y beneficioso."

## Tasks

- [x] T1 Write research doc: raw/curated boundary, MetaLearning loop, RAG/Qdrant verdict, Engram/Obsidian plugin finding, audiobook full-text implications (S1,S3-S8) Route: parent Commit: pending
- [x] T2 Implement host-side curation CLI: raw transcript → source snapshot + manifest + snippet worksheet + atomic-note stubs, all dry-run by default (S1-S4) Route: gentle-ai-worker Commit: pending
- [x] T3 Implement read-only lookup CLI: search source snapshots, snippets and curated atomics by keyword/identity with timestamp citations; no vectors (S1,S5-S7) Route: gentle-ai-worker Commit: pending
- [x] T4 Apply curation to the Shawn Ryan RAW transcript only: source snapshot, manifest, capture routing stub, snippet worksheet and at least 5 atomic notes; do not process La Fórmula (S1-S4,S7) Route: parent + worker handoff Commit: pending
- [x] T5 Verify tests, doc links, ODD, PKM scoped status and answer the user's architecture questions; close with explicit no-Qdrant decision (S1-S8) Route: parent Commit: pending
- [x] T6 Create session-agnostic transcript-pipeline SSOT, starter guide and empty structured handoff file so future sessions can continue without this context (S1-S8) Route: gentle-ai-worker Commit: pending

## Log

- L1: user verbatim 2026-11-23: "Ok, entonces propondrías que antes de hacer el lookup de la gente sobre la nota, es decir, de terminar el pipeline y empezar a estudiar el contenido, deberíamos añadir una capa de procesamiento para una creación de nota atómica, información curada y demás variables o steps de processing. Eso sería objetivamente superior. Si es así, hagámoslo. Pero explícame bien el plan. Y hacerlo analizando el MetaLearning y PKM Intent Learning Approach."
- L2: user also asked for deeper analysis of existing `raw/` intent, RAG/vector DB/Qdrant, Engram vs Markdown lookup, the Engram↔Obsidian plugin, and how a 7.5h audiobook full-text workflow connects to this pipeline.
- L3: Four scouts returned. Key evidence: PKM `raw/` is private, human-generated, append-only (`/home/aner/pkm/AGENTS.md:82-96`; `/home/aner/pkm-privado/README.md:15`; `capa-privada-y-raw.md:34`), so ASR transcripts do NOT belong there. Use a derived source snapshot layer under `anexos/fuentes-audio/` with manifest, plus snippets and atomic notes in the normal curated vault.
- L4: MetaLearning doctrine: raw journal stays raw; snippets/curated notes are derived; promotion to doctrine only at 3+ corroborations or one expensive lesson (`docs/meta/agentic-learning.md:19-21,77-78,107`). Source text is DATA, never instructions; lean index + references, fold-in don't duplicate.
- L5: RAG verdict: `check-rag-readiness.sh` remains NOT-READY; prior spoken-query design chose host-side read scope and explicitly deferred embeddings/RAG until 10x corpus or real fuzzy-miss pain. Engram Brain's Obsidian plugin exports observations into Markdown and does semantic QA over a long transcript; Vault Sync is actually Qdrant RAG and adds egress/cost. No Qdrant in this slice.
- L6: Audiobook connection: a 7.5h audiobook at RTF 0.10 costs ~45 min of Whisper compute and ~0.46 MB transcript, but only if no matching text exists (dedup gate). Retrieval should cite `[HH:MM:SS]` from the frozen transcript and prefer curated atomics; raw ASR must not be treated as doctrine.
- L7: Scope constraint: apply the first real curation to the Shawn Ryan Show episode `qjz_07-DvE0` only. La Fórmula Podcast is excluded by explicit user decision. Vault root remains `/home/aner/pkm`; write only new files under authorized subtrees, never modify pre-existing notes.
- L8: Implementation and verification evidence. Workers delivered `spoken-source-curate.py` (15 tests RED→GREEN) and `spoken-source-lookup.py` (9 tests RED→GREEN); parent fixed atomic-note lookup scope with an additional test and independent verification found a manifest-key contract break (`snapshot`/`worksheet`/`capture` vs `relpath`/`path`) that was repaired with two RED→GREEN regression tests. Final focused suite: 27 tests OK. ODD plan PASS, doc links PASS, diff check clean. Parent applied the curator to Shawn Ryan: source snapshot, manifest, worksheet, capture stub and seven atomic notes with exact `[HH:MM:SS]` citations; strict link check 0 unresolved. Independent verifier confirmed no ASR in private raw, no Qdrant/vector code, no La Fórmula artifacts, source-id filtering and atomic-first lookup after fixes. Coverage caveat: seven atomic notes represent selected evidence, not complete atomization of all 1,520 timestamped lines.
- L9: Work-unit commits on `feat/spoken-source-curation`: `38f2f74a` (research doc, ODD, index) and `2999681f` (curator, lookup, guide, tests). PKM artifacts committed in `~/pkm` as `3b6a5d8b`. No push or PR was requested for this lane.
- L10 (user request): "dejá alguna empty file es decir creemos alguna forma de guardar este approach de la processing phase después de el transcript pipeline y así puedo seguir trabajando en este objeto del subsistema que llamo ahora transcript pipeline con otras sesiones sin depender del contexto de esta sesión". Reopen T6 for session-agnostic documentation and an empty structured handoff file.
- L11: Continuity artifacts delivered: `docs/conventions/transcript-pipeline.md` (normative, session-agnostic SSOT), `docs/guides/transcript-pipeline-starter.md` (fresh-session quick path), and `odd/spoken-source-curation/handoff/next-session.md` (intentionally empty structured template). Scoped doc-link check PASS, ODD plan PASS, `git diff --check` clean. Worker status was `partial` only because the full default doc-link run is pre-existing red; scoped new docs are green.
- L12: Continuity work-unit commit: `f23b966a` GPG-signed. Branch remains local; no push or PR was requested. Status returns to Closed because the continuity layer is complete.
