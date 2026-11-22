# Miniflux RSS retention research

Answer whether RSS entries accumulate forever, whether a periodic DB wipe is justified, and how to study data growth over time. Deliverable is a `docs/research/` document plus its INDEX row.

Status: Active. Date: 2026-11-22.
Branch `docs/miniflux-rss-retention` from `forgejo/main` `825b7954436d46a47df1fa7c626a14a683ab0916`. Delivery: `single-pr`. Test runner: `scripts/check-doc-links.sh` plus doc diff review.
Lane: L2-L3 local (documentation only; no manifest or cluster mutation).

## Specs

- **S1** User request, verbatim: "Más datos, pero creo que tenemos que crear un Docs Research, ya que tengo preguntas. Por ejemplo, ¿se puede hacer un análisis de la evolución en el tiempo sobre la naturaleza de los datos de RSS? Ya que no sé si acumularé noticias a lo largo de los años si nunca se borrarán o en realidad tendríamos que hacer un wipe semanal o mensual, un schetchule del wipe de la MiniFlox DB. ¿Qué opinás? Es decir, si es RSS y se supone que son noticias y demás, ¿para qué necesito un Giga de noticias de hace un año? ¿Me entiendes?\n2: Luego de esto, es mejor que esta research para responder esta pregunta se incluye en el PR806 repuyemos y que ahí mergiemos o mergiemos 806 tiramos testing y creamos un PR de esta docs/ En paralelo?" Check: research answers the retention question with upstream evidence, rejects or qualifies the wipe, and explains how to measure evolution over time.
- **S2** Upstream defaults, verbatim from https://miniflux.app/docs/configuration.html: `CLEANUP_ARCHIVE_READ_DAYS` default `60`; `CLEANUP_ARCHIVE_UNREAD_DAYS` default `180`; `CLEANUP_ARCHIVE_BATCH_SIZE` default `10000`; `CLEANUP_FREQUENCY_HOURS` default `24`; `CLEANUP_REMOVE_SESSIONS_DAYS` default `30`. The docs state archiving "deletes non-bookmarked, non-shared read entries from the database and records a tombstone to prevent the same entry from being imported again" and "Set to `-1` to disable automatic archiving of read entries." One-shot command from https://miniflux.app/docs/cli.html: `miniflux -run-cleanup-tasks` ("Run cleanup tasks (delete old sessions and archive old entries)"). Check: doc quotes exact names and values.
- **S3** Upstream code behaviour from miniflux/v2 v2.3.5: `internal/storage/entry.go` `ArchiveEntries` issues `DELETE FROM entries ... starred is false AND share_code=''` plus `INSERT INTO entry_tombstones`; `internal/cli/cleanup_tasks.go` runs archiving for read and unread entries, cleans old sessions and orphan icons, and has no documented tombstone purge. Per-feed retention is not supported; open upstream issue #770 says "Today there is only one global retention policy". Blocking old items before storage is possible with rules `EntryDate=max-age:30d` (https://miniflux.app/docs/rules.html). Check: doc distinguishes physical deletion, tombstones, starred/shared survival, and pre-ingest filtering.
- **S4** Local gap: no `CLEANUP_*` env var under `apps/miniflux` (`apps/miniflux/base/helm-release.yaml` only sets `DATABASE_URL`, `METRICS_*` and the two proxy vars), so upstream defaults apply. `apps/miniflux/base/README.md:49-64` documents the 5Gi+3Gi sizing and the missing Barman payload; `docs/research/rss-reader-selection.md:19,21,25,167` frames the archive as lifespan-oriented and keeps full-text/OPML as the local asset. There is no Miniflux-specific retention decision anywhere in `docs/` or `odd/tasks/miniflux.md`. Check: doc states defaults apply and names the gap.
- **S5** Doctrine: `AGENTS.md:62` requires explicit confirmation for any delete/prune/overwrite; `docs/adr/115-agent-exec-lanes.md:59` requires per-operation authorization and forbids standing mutation authority; `docs/guides/storage-management.md:100,163-165,225` makes Barman the only Postgres backup plane and says a Cluster without `barmanObjectStore` does not merge. Repo research convention: `docs/research/<slug>.md` plus one newest-first row in `docs/research/INDEX.md` (`docs/research/INDEX.md:3-5`, "Other research" section). No Miniflux application metric series exist in vmsingle today, only `scrape_*` metadata, so a growth study needs instrumentation or scheduled DB-size sampling. Check: doc uses answer-first structure per `cognitive-doc-design/SKILL.md`, includes a measurement plan, and does not authorize a wipe.

## Tasks

- T1 [x] S1-S5 — Open lane, write this tracker plus Engram mirror. Route: inline. Commit identity: `06cede196131d484ecff5957e41e0b8728514c7f`.
- T2 [x] S1-S5 — Author `docs/research/miniflux-rss-retention.md` using answer-first structure and add one row to `docs/research/INDEX.md`. Route: delegated writer. Commit identity: `a140c0b73adb235595567d7cb21e16eff96b0ebb`.
- T3 [ ] S1,S5 — Run doc gates, commit, push and open PR with template body. Route: inline. Commit identity: pending (this slice).

## Post-merge (pending — PR #807)

- PR: https://forgejo.athanor.local/forgejo_admin/athanor/pulls/807. Merge token given 2026-11-22; this slot is written before the merge.
- [ ] Prove the merge by effect: `git fetch forgejo && git branch -r --contains ece5de4ddf1091f26e5f3e98e0b32631a20ffb93` names `forgejo/main`; PR state prints `merged`; `git rev-parse forgejo/main` is the merge commit.
- [ ] Research landed: `git show forgejo/main:docs/research/miniflux-rss-retention.md` contains the answer-first verdict and the `docs/research/INDEX.md` row resolves.
- [ ] Structural: `bash scripts/check-doc-links.sh`, `bash scripts/check-odd-plan.sh odd/tasks/miniflux-rss-retention.md` and `scripts/check-base-integrity.sh --base forgejo/main --all` on the merged tree; record exact verdicts, including pre-existing dead links outside this diff.
- [ ] Testing: `CONFORMANCE_CLUSTER=live mise run testing:contract`; document the verdict. This PR changes no manifest, so no new workload behaviour is expected.
- Close: tick each box with observed output, then flip the header to `(done YYYY-MM-DD)` in a later docs commit. Worktree retirement needs the separate `limpia` token.

## Log

- L1 (user, verbatim, 2026-11-22): "Más datos, pero creo que tenemos que crear un Docs Research, ya que tengo preguntas. Por ejemplo, ¿se puede hacer un análisis de la evolución en el tiempo sobre la naturaleza de los datos de RSS? Ya que no sé si acumularé noticias a lo largo de los años si nunca se borrarán o en realidad tendríamos que hacer un wipe semanal o mensual, un schetchule del wipe de la MiniFlox DB. ¿Qué opinás? Es decir, si es RSS y se supone que son noticias y demás, ¿para qué necesito un Giga de noticias de hace un año? ¿Me entiendes?"
- L2 (user, verbatim, 2026-11-22): "2: Luego de esto, es mejor que esta research para responder esta pregunta se incluye en el PR806 repuyamos y que ahí mergiemos o mergiemos 806 tiramos testing y creamos un PR de esta docs/ En paralelo?"
- L3 (decision, 2026-11-22): User selected "Merge #806 y research aparte". PR #806 was merged as `825b79544`; this lane is the separate research PR. No repush of #806 occurred.
- L4 (evidence, 2026-11-22): Explorer checked official Miniflux docs, CLI docs and v2.3.5 source. Defaults bound growth instead of accumulating years of entries; a periodic wipe is not justified and would be destructive with no Barman/off-site copy. Research must explain how to measure growth because no application-level metric series exist in vmsingle today.
- L5 (state, 2026-11-22): T1 and T2 done — handoff `odd/miniflux-rss-retention/handoff/t2-research.md` records the answer-first research, both signed commits, the unchanged 8 pre-existing doc-link findings and the explicitly refused wipe authority.
