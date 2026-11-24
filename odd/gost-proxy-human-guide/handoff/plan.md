# Handoff — gost-proxy-human-guide

Spec: `odd/tasks/gost-proxy-human-guide.md`, T1–T4, S1–S6. Read the tracker until `## Log`.

## Coverage

| Task | Specs | Outcome |
|---|---|---|
| T1 | S1,S2 | Audit completed from Engram, committed code and docs; verdict recorded in the guide's "Decision: should we continue?" section |
| T2 | S3,S4,S5 | `docs/guides/gost-egress-proxy-human-guide.md` authored and indexed in `docs/guides/README.md` (Door 2 + Full index) |
| T3 | S5,S6 | Scoped checks green; no manifest, cluster, host/VPS, consumer or secret touched |
| T4 | S4,S5 | Post-merge evidence and stale-doc correction landed in the guide, both research docs, the tracker and this handoff |

## Evidence

- **T1:** Engram observations for `media/arr-forward-proxy`, `odd/gost-egress-proxy/tasks`, `odd/gost-v3-migration/tasks`, `pr-chain-820-822` and `bugfix/miniflux-authelia-sso`. Code spot check on `forgejo/main` (`0891f0a2a`): v3 pin at `apps/media/gost/base/helm-release.yaml:39-41`, listeners at `:48-50`, CNP at `apps/media/gost/base/networking/cnp.yaml:7,22-40`. `git merge-base --is-ancestor` returned 0 for `feat/gost-v3` (`03b84a047`) and `docs/gost-egress-plan` (`718e10793`). `rg -i 'gost|http connect|forward proxy' docs/guides` found no human guide.
- **T2:** Guide contains quick path, current-state table, stable interface, five consumers plus the separate Miniflux sidecar, verification recipe with a proven/unproven split, rollback, continue verdict, residual gates and links to the existing research/TIL/ODD docs.
- **T3:** Exact commands, all exit 0:
  - `scripts/check-doc-links.sh docs/guides/gost-egress-proxy-human-guide.md docs/guides/README.md odd/tasks/gost-proxy-human-guide.md` → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`, `PASS: no new findings and no stale baseline entries`.
  - `scripts/check-odd-plan.sh odd/tasks/gost-proxy-human-guide.md` → `PASS odd/tasks/gost-proxy-human-guide.md`, `check-odd-plan: PASS 1 | FAIL 0`.
  - `bash tests/gost-v3-contract.sh` → `gost-v3 contract: 45 assertions, 0 FAIL`.

## T4 — post-merge evidence and stale-doc correction (2026-11-23)

- **Spec link:** tracker T4, S4/S5. Operator instruction (verbatim): "mergeá, tira post-mrege y testing, y ejecuta todo lo pendiente y posterior a eso".
- **Merge evidence recorded:** PR #838 merged into `forgejo/main` at `e01c4ed58547d05425bab77459444b41bd06580c`; `git merge-base --is-ancestor c89120f9… forgejo/main` = yes; 16/16 PR checks successful before merge.
- **Live evidence recorded (read-only, context `athanor`):** gost Deployment image `docker.io/gogost/gost:3.3.3@sha256:f266f957c6e4f8d433ed23202a5745fa4969d08f3f0ef034fb9357345e16ad67`; pod `gost-6f799799b6-rs5vt` 1/1 Running, 0 restarts; expected TCP-probe EOFs on `:8888`/`:1080`; successful CONNECTs from Lidarr `10.42.30.240` → `api.lidarr.audio:443` (HTTP 200), Radarr `10.42.61.41` → `api.radarr.video:443` (root 404, CONNECT established), Chaptarr `10.42.211.81` → `api2.chaptarr.com:443` (HTTP 200 via env/explicit lowercase proxy). Beets and Transcribe are CronJobs with no live pod; env/CNP shape stays covered by the offline contract.
- **Check evidence recorded:** post-merge `mise run testing:contract` (no cluster) → `probes: 7 | PASS 2 | SKIP 5 | FAIL 0 | verdict INCOMPLETE` (P3/P4/P5/P6/P7 need k3d/live — a real gap, not a regression); `mise run testing:workload` → `PASS 8 | FAIL 0 | INCOMPLETE 0`.
- **Edits:** new `## Post-merge evidence (2026-11-23)` in `docs/guides/gost-egress-proxy-human-guide.md`; dated post-merge notes plus historical labels in `docs/research/gost-egress-scope-decision.md` and `docs/research/gost-v3-migration.md`; tracker T4/Status/L8; this handoff section.
- **Boundary:** documentation only, review-ready; no commit, push, PR, manifest, ADR, index, script, cluster mutation or secret access. Continue and Tor/cluster-wide verdicts are unchanged.

## Boundary and residual work

**T1–T3 state:** No `kubectl`, k3d, Flux, host/VPS, manifest, ADR or secret access. The guide explicitly does not claim production rollout, anonymity or Tor. Open gates at that point were: live v3 observation and five consumers, stale research lines, Miniflux SSO bypass merge, gost metrics, Tor E1 leak tests, cluster-wide ADR, and the dangling Forgejo `PROXY_URL`; T4 above records the subsequent post-merge evidence and the two stale research corrections.
