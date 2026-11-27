# harness-gap-closure — doctrine gaps measured in the runner-migration session

Branch: `docs/harness-gap-closure` from `forgejo/main@f9c32d5c`. Worktree: `~/workspaces/homelab.docs-harness-gap-closure`.
TDD: off for skills/docs (no runner; precedent ci-perf-cache S12, runner sessions). Delivery: single PR, forecast <100 authored lines.
Route: direct-inline (no writer role available in this runtime — fallback recorded; edits are small, sequential, dependent).

## Specs

- S1 (gap 1, broken recipe): gt-core step 8b teaches `printf … | gt api … --input @-`, measured 2026-11-09 to fail under `mise run gt:agent --` with `open @-: no such file or directory` (stdin not forwarded — same gotcha host-seed.sh documents for itself).
- S2 (gap 3, runner CLI hole): `gt` has no `runner` subcommand; listing/deleting runners needs raw `api` with different routes per scope (`user/actions/runners` vs `admin/actions/runners`); DELETE needs `-i --silent` to surface status; none of this is in gt-core.
- S3 (gap 4, scattered ceremony): the migrate path delete-dead → POST → converge → force-sync → restart → verify → delete-old was rebuilt from 4 docs; it needs one runbook with the never-zero-live-runners rule.
- S4 (gap 6, restated numbers): README repeated `capacity: 2` while helm-release owns `capacity: 3`; doctrine: docs reference volatile values, never restate them.
- S5 (gap 7, docs-only PR evidence): template demands L1-L4; for docs-only the honest entry is `n/a` + "CI gate is the proof".
- S6 (gap 5, token cemetery): ~6 dead single-use UI tokens, no revoke-sweep protocol. DOC ONLY: add sweep section to forgejo-token-ceremony; live revokes are out of scope (destructive, per-item auth).
- S7 (gap 2 doctrine): scope claims in docs carry a measured-date; a 403 re-measures them (the `write:admin` claim was disproven 2026-11-09).

## Tasks

- [x] T1 (route: direct-inline; trigger evidence: read-only sweep, ~50 worktrees via git diff-name-only + marker rg): confirm no gap is implemented anywhere (BROKEN-RECIPE present in 3 branches, no --f-FIX, no sweep, no docs-only line anywhere). Evidence in session log.
- [ ] T2 (S1, S2; route: direct-inline, 1 file): gt-core 8b fix (`-f` fields, tempfile alt, stdin warning) + runner ops section (both scopes, DELETE flow, token-scope + GT_AGENT_TOKEN_PROPERTY note).
- [ ] T3 (S6; route: direct-inline, 1 file): forgejo-token-ceremony revoke-sweep section (list, filter stale/single-use, revoke one-by-one; no live revokes).
- [ ] T4 (S3, S4, S5, S7; route: direct-inline fallback — writer trigger fires on 4 files but no writer role exists in this runtime, so sequential inline with per-file review): README migration runbook, pr-body docs-only line, standard measured-date doctrine line, volatile-numbers doctrine line in its home doc.
- [ ] T5 (route: direct-inline, checks-only): `rg` secret-values in diff, base-integrity PASS, skill frontmatter sanity, work-unit commits signed, report + push/PR left to user.

## Log

- L1 (request verbatim): "con todo esto 'contexto curado', eonctras algun gap con respecto al harness? skill creation and/or extension, AGENTS.md, conventions y protocolos estandrizaxdios de cli, desigsn decisions, etc?"
- L2 (request verbatim): "leé otros worktrees para ver si no lo implementaron ya. Una vez confirmado eso, abri worktree e implementa da de punta a punta"
- L3 (T1 evidence): marker sweep 2026-11-09 — BROKEN-RECIPE (`--input @-`) in feat/alerts-pipeline-skill, fix/snapshot-backup, pilot/ci-job-metrics; zero `--f name=` fixes, zero sweep sections, zero docs-only lines repo-wide; HAS-NORESTATE hits are pre-existing unrelated phrasing.
- L4 (T4 deviation, decided 2026-11-09): the new reference-don't-restate doctrine is NOT applied to the two README `capacity: 3` spots in this slice — they are live-correct (helm-release runs 3) while `hardware-limits.md:73-81` still documents capacity=2 as current. Pointing README at a stale SSOT would trade a true statement for a false link. Fixing hardware-limits needs capacity-analyst evidence (that file itself demands 48h metrics), so it is filed as follow-up, not a drive-by edit.
