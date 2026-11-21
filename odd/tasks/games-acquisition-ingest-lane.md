# Games acquisition + own-media ingest lane
Branch: `feat/arr-stack-videogames`; implementation slices live in the existing `feat/sdrl-*` / `pilot/romarr-gaps` worktrees where ownership already exists. Delivery strategy: `ask-on-risk`. Test runners: `python3 -m unittest discover -s tests/scripts -v`, `bash scripts/check-doc-links.sh`; manifest checks per slice.

## Specs

S1 — “No deberíamos integrar un rol tracker. Para tener el pipeline de integración de todos esos juegos discos físicos escaneados. Diseña eso. Esa implementación.”
Acceptance: a host rip contract (operator-owned optical drive → `incoming/`), verified by DAT, converted to CHD, and published through the single writer into `games/<platform>/`. No tracker role in this path. Real-disc proof is evidence-gated by hardware.

S2 — “El tracker es un JACET o BitMagnet y esos tipos de proyectos. Recuerdo haber analizado BitMagnet y Chacket Previamente. Y la gente los había descartado, pero quiero reanalizar esa integración.”
Acceptance: a reanalysis slice that evaluates Jackett/BitMagnet as Torznab sources under the provider gate, records the decision, and does not assume Prowlarr has a games application type. Enabling any concrete source remains an operator decision, not an agent default.

S3 — “Es muy importante el dat se aplica antes de publicar. Parece bastante ordenado el orden que propones.”
Acceptance: every byte path verifies identity/size/hash in staging before `promote`; derived `.chd` artefacts are recorded in `manifest.jsonl`; `chdman verify` runs after conversion. Verified order: bytes → DAT → promote → publish.

S4 — “Y el por qué no sirve filtrar por categoría del índice es algo también relevante.”
Acceptance: the selector uses DAT identity, not Newznab/Torznab category IDs. `blueroms.yml`-style arbitrary mappings (`SNES/N64 → Console/NDS`, `PS1/PS2 → Console/PS3`) are never used as identity.

S5 — “Usar un agregador de índice de índices Tor ZNav NEU WZNAB y el DAT que verifica los bytes. Es decir, idealmente el workflow tiene que ser que haya un indexador de sitios donde puede haber bytes de torrents.”
Acceptance: the indexer-aggregator layer is modelled explicitly; the selector emits a candidate plus its source class; the writer consumes verified bytes only. The selector's output is an object, not just stdout text.

S6 — “Todos esos puntos ordenados deben quizás ser variables agnósticas a cualquier subsistema, ya sea de música, películas, videojuegos, libros, etcétera, del R Stack.”
Acceptance: the integrity subject is decoupled as `verify(candidate, verifier_ref) -> verdict`, with DAT as the games instance and FLAC / quality-profile as other instances. The single-writer/RO-reader boundary is expressed once and reused.

S7 — “Ok, muy buen feedback. Entonces, con toda esta información, ¿puedes crear el ODD para ejecutar todas esas implementaciones que encontramos necesarias en todo este análisis?”
Acceptance: this feature document, its Engram mirror and the visible todo exist before any source write. No implementation is performed in this slice.

## Tasks

- T1 (S3) — DONE. Fix T16 defects in `upstream:homelab.docs-task-t16-followup/scripts/rom-acquire.py`: derived `.chd` recorded with inherited provenance, library-relative `relpath` with legacy fallback, convert fails closed on unadmitted source, 8 committed tests. Risk: item 3; independent verifier found the grantor-less row and the fix was re-verified GREEN. Commit: `fb8d503bd`.
- T2 (S1,S3) — DONE. PS1 adapter T3 closed: unified `VERIFIED` verdict and same-basename CUE dedup with a failing test first; 78 tests OK. Commit: `22a27a717`.
- T3 (S1,S3) — DONE. PS2 DVD adapter T3 closed: 136 tests OK, DAT-before-`createdvd` gate preserved, no decryption added. Commit: `c9fab9fac`.
- T4 (S1,S3) — DONE for contract and fixtures: `scripts/rip-disc.sh` + 70-assertion shell suite + guide. Real-disc proof remains blocked on operator hardware. Commit: `3b207f513`.
- T5 (S1,S3,S6) — DONE for local authoring: suspended single-writer CronJob, whole `/data` mount, RO staging, 5 regression tests, kustomize+kubeconform PASS. Risk: item 3; independent verifier PASS. Cluster adoption remains an operator decision. Commit: `93e0e759e`.
- T6 (S1,S6) — DONE for synthetic restore proof: `emu-restore.sh`, byte-identical round-trip, smoke keeps 3/3 PASS, 227 tests OK. Real-disc boot proof remains blocked on operator media. Commit: `750a71c5e`.
- T7 (S2,S4,S5) — DONE: `build_candidate()` object API with unchanged CLI, 337 tests OK. Risk: item 3; independent verifier found 0 CLI differences and no forbidden-token leakage. Commit: `9a908d0aa`.
- T8 (S2,S5) — DONE with operator decision DEFER: no BitMagnet, no Jackett, no private tracker, allowlist unchanged. Parent research only; no source activation. Commit: n/a (this document).
- T9 (S1-S7) — DONE: consolidated spot check of all seven runners PASS (8/78/136 tests, 70 assertions, 5 tests, 227 tests, 337 tests); scoped doc-link checks PASS; verifier scratch dirs removed. Commit: n/a.

## Log

L1 (user request, verbatim): “Ok, muy buen feedback. Entonces, con toda esta información, ¿puedes crear el ODD para ejecutar todas esas implementaciones que encontramos necesarias en todo este análisis?”

L2 (prior user strings carried into this feature, verbatim): “No deberíamos integrar un rol tracker. Para tener el pipeline de integración de todos esos juegos discos físicos escaneados. Diseña eso. Esa implementación.” / “El tracker es un JACET o BitMagnet y esos tipos de proyectos. Recuerdo haber analizado BitMagnet y Chacket Previamente. Y la gente los había descartado, pero quiero reanalizar esa integración.” / “Es muy importante el dat se aplica antes de publicar. Parece bastante ordenado el orden que propones.” / “Todos esos puntos ordenados deben quizás ser variables agnósticas a cualquier subsistema, ya sea de música, películas, videojuegos, libros, etcétera, del R Stack.”

L3 (evidence): one read-only scout mapped exact edit surfaces and runners. T16 defects live in the merged `upstream:homelab.docs-task-t16-followup/scripts/rom-acquire.py` (lines 105,110,171,181,194), no `test_rom_acquire.py` exists; adapter suites are `upstream:homelab.feat-sdrl-ps1-disc-adapter/tests/scripts/test_sdrl_ps1_disc.py` (77 tests) and `upstream:homelab.feat-sdrl-ps2-dvd-adapter/tests/scripts/test_sdrl_ps2_dvd.py` (136 tests), both with T3 close commits pending; no physical rip script exists; host→`media/games` handoff is explicitly out of scope of the engine (`sdrl-ingest-pipeline.md:178`); emu smoke is 3/3 PASS but negative evidence only; selector emits stdout at `bytes_source_selector.py:245`; BitMagnet verdict is DEFER (`docs/research/bitmagnet.md:3`); no games Torznab source admitted (`source-allowlist.json:14-18,57-73`). No ODD name collision found.

L4 (non-goals): this feature does not edit the provenance/restriction docs the user placed out of scope for planning; does not enable any concrete tracker or source automatically; does not push or open a PR.

L5 (delivery): feature doc committed at `eb37ac44`; the scoped doc-link check reported three cross-worktree paths as dead, fixed with the `upstream:` escape in follow-up commits; scoped doc-link recheck is the acceptance proof. Strategy remains `ask-on-risk`; no push or PR.

L6 (operator decision, 2026-11-18): after the T8 reanalysis summary, the user chose “Mantener DEFER”. Rationale communicated at runtime: a private tracker adds ratio obligations, invite/account risk and domain maintenance while Prowlarr has no games application type; BitMagnet needs >=120GB and three triggers; Jackett only helps for a definition-less private tracker. No allowlist change.

L7 (verification): independent verifiers covered T1, T5 and T7 (all named Risk item 3). T1 exposed a grantor-less manifest row on unadmitted convert; fixed with fail-closed exit 7 and pinned by `test_rom_acquire_regressions.py`. T5 exposed an exit-code doc mismatch; fixed to 3/8 and pinned by `test_games_publish.py`. T7 had no findings; `test_selector_t7_compact.py` pins the CLI contract. Final parent spot check: T1 8 tests OK, T2 78 OK, T3 136 OK, T4 70/70 assertions, T5 5 OK, T6 227 OK, T7 337 OK. Remaining unproven by design: real optical-disc dump, real PS2 DVD image, real-game emulator boot, cluster reconciliation; all declared as blockers, not passes.
