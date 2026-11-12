# ODD: feat/prowlarr-trackers — tracker egress toFQDNs (minimum viable)

Status: Active. Date: 2026-11-12.
Branch `feat/prowlarr-trackers` (base `forgejo/main` `0c40ba62`, fresh).
Lane: CNP-only slice — one rule in `apps/media/base/networking/cnp.yaml` plus
README. No live pre-merge cluster access from this worktree.
TDD: n/a (manifest; verify by gates, CNP dry-run shape, post-merge effect).
Delivery: `ask-on-risk`.
Worktree: `~/workspaces/homelab.feat-prowlarr-trackers`. Read this file until
`## Log` before any work.

## Specs

- **S1** (operator decision 2026-11-12, verbatim): "ok, confirmao la toFQDNs
  de 17, ejecuta" — minimum viable set: Nyaa.si + YTS + LimeTorrents +
  AnimeTosho (5+5+5+2 = 17 FQDNs). Phase 2 (1337x/TPB) only on measured
  misses, never preemptively.
- **S2** (operator 2026-11-12, verbatim): "no tengo ninguna cuenta de nada
  de torrent o arr stack aun" — zero private accounts; publics only.
- **S3** (inherited S8, `odd/tasks/prowlarr.md`): enumerate `toFQDNs`, never
  `toEntities: [world]`; a per-indexer exception only with a recorded reason.
- **S4** (T12 stands): FlareSolverr stays deferred as a separate workload —
  no indexer in the S1 set needs it, and a solver is an unenumerable egress
  by construction. Revisit if 1337x is ticked or an in-set indexer 403s
  persistently past base-URL alternatives.

## Tasks

Every task is a signed (`git commit -S -s`) work-unit commit on
`feat/prowlarr-trackers`.

- T1 [ ] S1, S2, S3 — Author the tracker `toFQDNs` rule (17 `matchName` on
  443/TCP, one block, per-indexer WHY comments with definition sources) and
  flip the README egress section from pending to written. Route: inline (one
  CNP + one doc edit, already understood). Evidence: `odd/prowlarr/handoff/t3-indexer-candidates.md`
  plus upstream definitions (`Prowlarr/Indexers`, `nyaasi.yml` 2026-08-20,
  `yts.yml` 2026-10-01, `limetorrents.yml` links re-verified 2026-11-12,
  `animetosho-xyz.yml` 2026-09-30 + out-of-`links:` host
  `feed.animetosho.net`).
- T2 [ ] Gates on the merged tree: `validate-kustomize.sh`,
  `validate-kubeconform.sh`, `check-namespaces.sh`, `k8s:`-prefix rg
  (zero hits outside ADRs), `check-base-integrity.sh --all`. `check-adr.sh`
  only if `docs/adr/**` touched (not in scope).
- T3 [ ] Push + PR against `forgejo` (`-R forgejo_admin/athanor`, template
  body-file, `type:feature`, assignee operator). Merge stays the operator's
  (fresh-session review per repo rule).
- T4 [ ] Post-merge: `flux reconcile`, rollout `1/1`, `/ping` 200, then the
  operator adds the 4 indexers in the Prowlarr UI as the live proof (the
  Radarr sync criteria themselves belong to the Radarr slice, T11).

## Checks applicable to every task

`scripts/validate-kustomize.sh` → `scripts/validate-kubeconform.sh` →
`scripts/check-namespaces.sh` → `k8s:`-prefix rg → `check-base-integrity.sh
--base forgejo/main --all` at close. No `Co-Authored-By`, every commit
`git commit -S -s`. No secret material in policies or docs (names only).

## References

- `odd/tasks/prowlarr.md` (F6 open question, S7 no-family-CCNP, S8 enumerate,
  S12/T10 FlareSolverr-deferred, T7–T11 open slices)
- `odd/prowlarr/handoff/t3-indexer-candidates.md` (ticked table, verbatim links)
- `.agents/skills/design-cilium-policy/SKILL.md` (Gates A/B/C, no `:53`, short
  `k8s:` form) + `apps/renovate/base/networkpolicy.yaml:50-68`
  (`matchName`/`matchPattern` precedent)

## Log

- L1 — User verbatim thread (2026-11-12): asked whether the private-indexer
  list is the pending analysis and whether exploration is needed or info
  suffices → presented `t3-indexer-candidates.md`, asked tick question →
  user: thorough broad-vs-minimum analysis wanted; "no tengo ninguna cuenta
  de nada de torrent o arr stack aun" → analysis delivered (surface, hit
  rate vs quality, reliability, sync cost, scope; recommendation: Phase 1 =
  Nyaa + YTS + LimeTorrents + AnimeTosho ≈ 17 FQDNs, 1337x/TPB conditional,
  FlareSolverr stays deferred) → user verbatim: "ok, confirmao la toFQDNs
  de 17, ejecuta". Scope authorized: this doc as commit #1; rule + README as
  commit #2; push + PR; merge stays the operator's.
- L2 — Post-merge PR 420 (`45be1800`) + agentic API attempt (2026-11-12):
  reconcile green (all layers @ merge), CNP live with 20 FQDNs (3+17),
  pod 1/1, `/ping` 200. Indexer add via API solved without UI
  (`POST /indexer/test` validates w/o persisting; needs `appProfileId: 1`
  + `definitionFile`; YAML defaults apply) but create/test is blocked:
  Prowlarr downloads definitions from `indexers.prowlarr.com:443` on cache
  miss and cluster-wide external egress is down (`Errno 113` in prowlarr
  AND in untouched ddns-updater; DNS ok — platform incident, out of slice).
  Finding from the YAML read: YTS queries `https://{{ .Config.apiurl }}/…`
  (default verbatim `movies-api.accel.li`), not the site links — added here
  as the 18th FQDN (3+18 = 21 total on merge). Live indexer test rides
  post-egress.
