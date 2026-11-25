# ODD: offrepo-research-index — HEAD limpio, research curada fuera del repo
Status: Active — branch `refine/offrepo-research-index`, base `forgejo/main`. History rewrite is explicitly NOT in scope.

## Specs
- S1: [verbatim request retained in Engram: odd/offrepo-research-index/tasks]
- S2: "mover todas las .md y despues simplemente decirle a los agentes de gentle-shell en homelab/ que lean ~/sysadmin sería la mejor implementacion de privacy & usability/functionality? sería buena idea crear un index.md like docs para esto? es decir, hay implemetnaciones y analisis que REQUIEREN leer docs de OTRO repo, y eso tiene que estar indexado en las .md files del homelab/ repo y engram. Te parece? es viable mecanicmaente? pensa deeply el COMO"
- S3: "hay un worktree que planeaba hacer un rewrite masivo de la git history, por eso era un worktree dedicado, trata de encontrarlo y su docs .md, asi lo pones como pending operation de su flow. Pero vos, ahora, NO hagas eso, y limpia HEAD, alcanza con eso por ahora, opcion 1"
- S4: "Sí, incluir" — de-naming of the 6 code/test files is in the same slice.
- S5: "Sí, privado" — both ~/sysadmin remotes are private; destination is safe.
- S6: "Mirror bajo research/" — `docs/research/homelab-acquisition-sources/` with mirrored subpaths.

## Tasks
- T1 (S2,S6): `docs/conventions/cross-repo-references.md` + `docs/research/external-research-index.md` — typed XREF ids, neutral filenames, no source names in homelab. Route: worker.
- T2 (S1,S2): neutralise or remove every homelab `.md` matching the AA inventory; sensitive content lives only in the sysadmin lane via XREF ids. Route: worker.
- T3 (S4,S1): de-name code/tests (`src/pansofia_state_pipeline/registry.py`, `scripts/abs-metadata-discover.py`, `scripts/audiobook-url-ingest.py`, `tests/scripts/test_abs_metadata_discover.py`, `tests/scripts/test-pansofia-state-pipeline.sh`, `odd/pansofia-state-pipeline/testing-plan.md`) to generic denied-source ids. Route: worker.
- T4 (S2): mirror the index in Engram (`homelab/external-research-index`) and add the agent-facing pointer rule. Route: worker.
- T5 (S1,S2): `scripts/check-external-index.sh` — validate every `XREF-\d+` against the index; regenerate `doc-links.baseline` honestly (no blanket --update). Route: worker.
- T6 (S1,S2): checks — zero banned literals in homelab HEAD docs/code/tests, check-doc-links NEW/STALE 0, validator PASS, odd-plan and vocabulary gates, no secret material. Route: worker.
- T7 (S3): record the deferred history rewrite in sysadmin `odd/publish-surface/pending-wipe.md` from the sysadmin lane; do not execute it. Route: worker (sysadmin lane).
- T8 (S1-S7): work-unit commits on both lanes; record SHAs here; close. Route: parent.

## Log
- L1 (user, verbatim): [verbatim request retained in Engram: odd/offrepo-research-index/tasks]
- L2 (user, verbatim): "mover todas las .md y despues simplemente decirle a los agentes de gentle-shell en homelab/ que lean ~/sysadmin sería la mejor implementacion de privacy & usability/functionality? sería buena idea crear un index.md like docs para esto? es decir, hay implemetnaciones y analisis que REQUIEREN leer docs de OTRO repo, y eso tiene que estar indexado en las .md files del homelab/ repo y engram. Te parece? es viable mecanicmaente? pensa deeply el COMO"
- L3 (user, verbatim): "hay un worktree que planeaba hacer un rewrite masivo de la git history, por eso era un worktree dedicado, trata de encontrarlo y su docs .md, asi lo pones como pending operation de su flow. Pero vos, ahora, NO hagas eso, y limpia HEAD, alcanza con eso por ahora, opcion 1"
- L4 (user answers): "Sí, incluir" (code/tests); "Sí, privado" (sysadmin remotes); "Mirror bajo research/" (destination).
- L5 (evidence): 29 files match AA in canonical forgejo/main (23 relevant, 6 false positives). Canonical ADR-132 is `132-decloud-geo-stack.md` Accepted; the AA-scope ADR and `odd/tasks/acquisition-vpn-planes.md` exist only in an out-of-tree worktree.
- L6 (evidence): `scripts/check-doc-links.sh` escapes backticked `upstream:` by non-match; there is no validator for such pointers. `~/sysadmin/docs/research/README.md:5-20` already uses a File/Domain/Pinned/Kind/Scope discovery table.
- L7 (decision): HEAD-only clean. Git history is preserved; the rewrite remains pending in `feat/publish-surface-audit` / `~/sysadmin/odd/publish-surface/pending-wipe.md`.
- L8 (cleanup, 2026-11-24): the 18 upstream paths in `docs/research/external-research-index.md` now match the mirror frontmatter `xref:` ids (17 corrected; XREF-002 already matched). XREF-001's whole-file provenance was diffed verbatim against the committed original before the research pointer was renamed to `docs/research/external-acquisition-decision.md`; no stale reference remained and `scripts/doc-links.baseline` needed no entry change. The four banned literals in the two spoken-library skill files were replaced by XREF-009/XREF-010 pointers with the deny rules intact, and the verbatim ODD request lines were replaced by Engram pointers. Measured: `bash scripts/check-external-index.sh` → PASS, 18 referenced ids | 18 indexed ids | 18 upstream paths checked, exit 0; `bash scripts/check-doc-links.sh` → 528 files scanned | findings 18 | baseline 18 | NEW 0 | stale 0, PASS, exit 0; repo-wide `rg -n --no-ignore --hidden` for the banned literal set → zero matches (exit 1 = no matches), including zero matches for the retired filename.
- L9 (work units, 2026-11-24): homelab slice `3f28ce95de9f37fabac86b19c764bd269378b2ce` (`refine(docs): move acquisition-source research off-repo`, 29 files, +339/-151, GPG-signed); sysadmin companion `7a99661739b19538a69f3464dcfd60d3934c6495` (`docs(research): host homelab research under XREF ids`, 21 files, +840). Slice boundary: cumulative authored lines since main exceed the ~400-line target; record the boundary here and choose the delivery shape (chained PR or split) when publishing. No push, PR, force-push or history rewrite was performed.
- L10 (rebase, 2026-11-24): private rebase onto forgejo/main@0db352778 rewrote the slice to 0b84024888cf6f5c9b5f89f92f733aea210451dc; no shared history was rewritten (all branches private, no upstream). Final PR chain: this parent first, then the four children.
