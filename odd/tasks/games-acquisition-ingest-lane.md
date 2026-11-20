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

- T1 (S3) — Fix the T16 defects in `upstream:homelab.docs-task-t16-followup/scripts/rom-acquire.py`: record derived `.chd` in `manifest.jsonl`, make `relpath` portable, add committed tests under `upstream:tests/scripts/`. Route: bounded writer in the worktree owning the merged script. Risk: item 3 (manifest consumed by verify/publish). Runner: `python3 -m unittest discover -s tests/scripts -v`. Commit: pending.
- T2 (S1,S3) — Close PS1 adapter T3: commit/merge evidence and one unified `VERIFIED` verdict; tests `upstream:homelab.feat-sdrl-ps1-disc-adapter/tests/scripts/test_sdrl_ps1_disc.py` (77 tests). Route: writer in `feat/sdrl-ps1-disc-adapter`. Commit: pending.
- T3 (S1,S3) — Close PS2 DVD adapter T3: commit/merge evidence and DAT-before-`createdvd` gate; tests `upstream:homelab.feat-sdrl-ps2-dvd-adapter/tests/scripts/test_sdrl_ps2_dvd.py` (136 tests). Route: writer in `feat/sdrl-ps2-dvd-adapter`. Commit: pending.
- T4 (S1,S3) — Implement the host rip contract: command shape (`redumper`/`cdrdao`), per-track logs and hashes, output to `incoming/<platform>/`; fixtures prove naming and hashing without a drive. Route: writer in the design lane worktree. Blocked for real-disc proof on operator hardware. Commit: pending.
- T5 (S1,S3,S6) — Implement the publish handoff into `media/games/<platform>/` as a Job/CronJob with the single-writer mount (whole `/data`, no `subPath`) and RomM RO `subPath`; local validation only. Route: writer in the worktree owning games workloads. Risk: item 3 (single-writer contract shared with readers). Commit: pending.
- T6 (S1,S6) — Add save/BIOS restore proof: extend the emu smoke with a real disc image and a restore round-trip; keep saves/BIOS out of `media/games`. Route: writer in `feat/sdrl-emu-as-code`. Blocked for real-image proof on operator media. Commit: pending.
- T7 (S2,S4,S5) — Turn the selector/policy bridge from print-only into a candidate object that feeds the writer; keep `source-allowlist.json` as the operator's decision surface. Route: writer in the worktree owning `bytes_source_selector.py`. Risk: item 3 (selector contract consumed by other lanes). Commit: pending.
- T8 (S2,S5) — BitMagnet/Jackett reanalysis slice: provider-gate verdict, Torznab definition or Generic Torznab path, and explicit “no games app type” handling. Route: parent research, no source activation. Commit: pending.
- T9 (S1-S7) — Run each slice's focused tests plus `bash scripts/check-doc-links.sh` and record verdicts in this document. Route: inline parent. Commit: n/a.

## Log

L1 (user request, verbatim): “Ok, muy buen feedback. Entonces, con toda esta información, ¿puedes crear el ODD para ejecutar todas esas implementaciones que encontramos necesarias en todo este análisis?”

L2 (prior user strings carried into this feature, verbatim): “No deberíamos integrar un rol tracker. Para tener el pipeline de integración de todos esos juegos discos físicos escaneados. Diseña eso. Esa implementación.” / “El tracker es un JACET o BitMagnet y esos tipos de proyectos. Recuerdo haber analizado BitMagnet y Chacket Previamente. Y la gente los había descartado, pero quiero reanalizar esa integración.” / “Es muy importante el dat se aplica antes de publicar. Parece bastante ordenado el orden que propones.” / “Todos esos puntos ordenados deben quizás ser variables agnósticas a cualquier subsistema, ya sea de música, películas, videojuegos, libros, etcétera, del R Stack.”

L3 (evidence): one read-only scout mapped exact edit surfaces and runners. T16 defects live in the merged `upstream:homelab.docs-task-t16-followup/scripts/rom-acquire.py` (lines 105,110,171,181,194), no `test_rom_acquire.py` exists; adapter suites are `upstream:homelab.feat-sdrl-ps1-disc-adapter/tests/scripts/test_sdrl_ps1_disc.py` (77 tests) and `upstream:homelab.feat-sdrl-ps2-dvd-adapter/tests/scripts/test_sdrl_ps2_dvd.py` (136 tests), both with T3 close commits pending; no physical rip script exists; host→`media/games` handoff is explicitly out of scope of the engine (`sdrl-ingest-pipeline.md:178`); emu smoke is 3/3 PASS but negative evidence only; selector emits stdout at `bytes_source_selector.py:245`; BitMagnet verdict is DEFER (`docs/research/bitmagnet.md:3`); no games Torznab source admitted (`source-allowlist.json:14-18,57-73`). No ODD name collision found.

L5 (delivery): feature doc committed at `eb37ac44`; the scoped doc-link check reported three cross-worktree paths as dead, fixed with the `upstream:` escape in follow-up commits; scoped doc-link recheck is the acceptance proof. Strategy remains `ask-on-risk`; no push or PR.

L4 (non-goals): this feature does not edit the provenance/restriction docs the user placed out of scope for planning; does not enable any concrete tracker or source automatically; does not push or open a PR.
