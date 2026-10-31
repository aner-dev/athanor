# tea-removal — port-first, delete-second (gt retains full CLI coverage)

Branch: `refactor/tea-removal` (base `forgejo/main`).
Predecessor: `feat/gt-migration` (merged as #234; doc at `odd/tasks/gt-migration.md`,
mirror `odd/gt-migration/tasks`). This slice completes it: zero `tea` left.
TDD: off (no configured runner for this area; ordinary functional checks:
shell suites, live read-only probes, parity diffs, `check-base-integrity.sh`).
Delivery: `ask-once` — single PR unless deletions push past ~400 authored
changed lines (tea wrapper + suite deletion alone may exceed it; decide at commit time).

## Specs

- S1 (verbatim, mandatory, 2026-10-31): "pero para, perdemos y/o sacrificamos
  funcionalidad con estos cambios planeados? Porque eso es mandatory."
- S2 (verbatim, 2026-10-31): "todos los 'gaps funcionales' que aparecen al
  borrar todo lo de 'tea' podemos cubrirlos con `gt api + jq`? si es así,
  sería perfecto; borrariamos tea definitivaemnte y cerrariamos todos los gaps
  funcionales."
- S3 (measured 2026-10-30/31): every live `tea` use maps to `gt`/`gt api`.
  `GET .../actions/runs` → 200 on Forgejo 15.0.5 (`gt api` proven); `tea run
  view/logs` 404 on jobs endpoint for BOTH clients (already degraded, not a
  loss); per-job logs need `fj-ex` regardless of client.
- S4 (upstream, filed 2026-10-31): `gitea/cli#54` (graceful `run` degradation,
  refs #53) + `forgejo/forgejo#15091` (implement workflows-list; no dup found).
  Neither blocks this slice: the port uses `gt api`, not `gt run`.
- S5 (scope): delete `scripts/tea-forgejo.sh`, `scripts/tea-check-scopes.sh`
  + manifest, `tests/scripts/test-tea-forgejo-wrapper.sh`, `mise.toml` tea pin
  (+ lock refresh); rename skill dirs `tea-core`→`gt-core`,
  `tea-pr-workflow`→`gt-pr-workflow`, `worktrunk-tea-flow` stays or renames
  (worker decides by ref count, records verdict); rename
  `docs/guides/tea-agent-skills.md`→`gt-agent-skills.md`; fix operative refs
  (`worktree-workflow.md:144` `tea pr merge`, `branch-worktree-naming.md:80`,
  `forgejo-ci-self-healing` ×2, `github-cli-standard.md:479` pattern,
  `pr-standard.md:10` labels note — verify each, don't blindly sed).
  Historical mentions (TILs, ADRs, incident prose) stay untouched.

## Tasks

- [x] T0 — This doc + first commit (parent, inline).
- [x] T1 — Port `scripts/ci-watch.sh` SHA→run resolution (TEA_WRAPPER) to
    `gt api .../actions/runs + jq`. Parity criterion (S1, MANDATORY): same
    sample of SHAs (incl. recent runs) resolves to identical run IDs via both
    paths; same exit codes/output shape. Remove TEA_WRAPPER after parity.
    Route: worker. Commit with parity evidence. DONE 2026-10-31: GT_WRAPPER +
    jq max_by; live parity 416bb86→451, 4714ed8→450, 1f016f3→446 identical;
    deadbee exit 2; run 451 full poll exit 1 + corte.
- [x] T2 — Port `scripts/ci-logs.sh` list-only fallback to `gt api`; delete
    tea files + mise pin (parent refreshes lock via `mise install`); update
    docs per S5 with per-file verdict. Route: worker (+ parent lock).
    Commit: deletions + docs. DONE 2026-10-31: fallback → gt api runs list;
    git-rm 4 tea files; pin + tea:check-scopes block gone; lock refreshed
    (tea entries removed); docs/skills deferred to T3.
- [x] T3 — Rename skill dirs + guide per S5; fix ALL refs (report count);
    human removes `~/.local/bin/tea-forgejo` shim (out of repo, not ours).
    Route: worker. Commit with T2 if under budget else separate. DONE 2026-10-31:
    3 git-mv renames, 14 operative fixes across 9 files + 2 parent gaps
    (src-image-pipeline:181, gateway-49297:139); worktrunk-tea-flow STAYS
    (0 operative refs, all hits historical-exempt). Separate commit (T2 already
    landed as b8fa985d; rebased onto forgejo/main@b3970942 as 06aafec9.)
- [x] T4 — Closeout: gt suite green, live read-only probes, parity log,
    `check-base-integrity.sh --base forgejo/main --all`, `Risk:` per item.
    Route: worker verdict + parent countersign. DONE 2026-10-31: verify
    mvwky3dc-4-8eep all PASS (suite 22/22, doctor :443 200, runs list 200,
    sweep clean excl. historical TIL path); parent: suite 22/22 rerun GREEN,
    base-integrity PASS (ancestry + tree-drift; 9 behind, AGENTS.md conflict
    candidate → rebase at PR time).

## Log

- L1 (verbatim, 2026-10-31): "hagamos una review de todo el 'gt integration
  y migration' vs 'tea'."
- L2 (review 2026-10-31, parent): live tea surface = ci-watch TEA_WRAPPER,
  ci-logs fallback, `tea:check-scopes`, docs refs (§worktree-workflow:144,
  branch-worktree-naming:80, ci-self-healing ×2, github-cli-standard:479,
  pr-standard:10), skill dir names, wrapper+tests+manifest+pin. All portable
  per S3. Human created worktree `refactor/tea-removal` + asked for this doc.
- L3 (2026-10-31): Forgejo 15→16 upgrade is a SEPARATE track (rationale prompt
  handed to fresh session; not this doc). #11915 (jobs endpoint) postdates our
  15.0.5 — upgrade is pure gain, pending its own ODD.
- L4 (T1 done 2026-10-31, worker mvwko8hk-1-nimc + parent countersign):
  `gt api "repos/$REPO/actions/runs?limit=100"` (no leading slash, -R injected)
  →200; SHA filter jq startswith + max_by matches old python3 max (dup-SHA
  1f016f3→446 not 442); parent: bash -n OK, dry-run OK, tea refs gone except
  pre-existing fj-ex python3 guard.
- L5 (T2 done 2026-10-31, worker mvwkry22-2-dldz + parent countersign + lock):
  ci-logs fallback → `gt-forgejo.sh api "repos/$REPO/actions/runs?limit=20"`
  (fj-ex primary untouched, exit shape preserved); live gt api limit=2 →200;
  parent: bash -n OK, dry-run OK, scripts/+mise.toml clean of deleted-file refs
  (only gt-forgejo.sh:5 successor note, T3 scope); `mise install` refreshed
  lock (tea entries gone). Flagged pre-existing (untouched, for T4):
  `if ! cmd; then rc=$?` yields rc=0 in failure branch.
- L6 (T3 done 2026-10-31, worker mvwku65l-3-d5ll + parent countersign):
  renames clean (R/RM), rg operative-refs CLEAN excl. historical; bash -n OK;
  pr-standard:10 rewrite accepted (gt label list rc=0 live); forgejo-ci-self-healing
  §9 neutralized, AGENTS.md:128 anecdote kept as history (asymmetry flagged,
  accepted). Delivery: ask-once single PR — deletions (~900 lines, one coherent
  unit) exceed the ~400 heuristic by nature; no chain (stacked slices of pure
  deletions add review cost, not focus). Slice boundary: T1+T2+T3 in one PR.
- L7 (T4 done 2026-10-31, verify mvwky3dc-4-8eep + parent countersign):
  S1 PASS (parity + live 200s + suite green), S2 PASS with boundary (per-job
  logs fj-ex-only on both clients, no loss), S5 PASS (tea files absent, gt paths
  present). Post-rebase 2026-10-31: onto forgejo/main@b3970942 clean (5/5, no
  conflicts); suite 22/22 rerun GREEN, sweep CLEAN, base-integrity PASS
  (0 behind, no overlap). `Risk:` T1 low (gt api+jq resolution; fj-ex still
  per-job truth); T2 low (list-only fallback, exit shape kept; deletions
  versioned restorable); T3 low (docs/renames only). Advisories (out of scope,
  untouched): gt suite /tmp/opencode sandbox assumption; pre-existing
  `if ! cmd; then rc=$?` rc=0 quirk. Human-owned: ~/.local/bin/tea-forgejo
  shim removed 2026-10-31 (`.bak` remains, human call); push/PR/merge.
