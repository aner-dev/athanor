# Handoff — gost-proxy-human-guide

Spec: `odd/tasks/gost-proxy-human-guide.md`, T1–T3, S1–S6. Read the tracker until `## Log`.

## Coverage

| Task | Specs | Outcome |
|---|---|---|
| T1 | S1,S2 | Audit completed from Engram, committed code and docs; verdict recorded in the guide's "Decision: should we continue?" section |
| T2 | S3,S4,S5 | `docs/guides/gost-egress-proxy-human-guide.md` authored and indexed in `docs/guides/README.md` (Door 2 + Full index) |
| T3 | S5,S6 | Scoped checks green; no manifest, cluster, host/VPS, consumer or secret touched |

## Evidence

- **T1:** Engram observations for `media/arr-forward-proxy`, `odd/gost-egress-proxy/tasks`, `odd/gost-v3-migration/tasks`, `pr-chain-820-822` and `bugfix/miniflux-authelia-sso`. Code spot check on `forgejo/main` (`0891f0a2a`): v3 pin at `apps/media/gost/base/helm-release.yaml:39-41`, listeners at `:48-50`, CNP at `apps/media/gost/base/networking/cnp.yaml:7,22-40`. `git merge-base --is-ancestor` returned 0 for `feat/gost-v3` (`03b84a047`) and `docs/gost-egress-plan` (`718e10793`). `rg -i 'gost|http connect|forward proxy' docs/guides` found no human guide.
- **T2:** Guide contains quick path, current-state table, stable interface, five consumers plus the separate Miniflux sidecar, verification recipe with a proven/unproven split, rollback, continue verdict, residual gates and links to the existing research/TIL/ODD docs.
- **T3:** Exact commands, all exit 0:
  - `scripts/check-doc-links.sh docs/guides/gost-egress-proxy-human-guide.md docs/guides/README.md odd/tasks/gost-proxy-human-guide.md` → `3 file(s) scanned | findings 0 | baseline 0 | NEW 0 | stale 0`, `PASS: no new findings and no stale baseline entries`.
  - `scripts/check-odd-plan.sh odd/tasks/gost-proxy-human-guide.md` → `PASS odd/tasks/gost-proxy-human-guide.md`, `check-odd-plan: PASS 1 | FAIL 0`.
  - `bash tests/gost-v3-contract.sh` → `gost-v3 contract: 45 assertions, 0 FAIL`.

## Boundary and residual work

No `kubectl`, k3d, Flux, host/VPS, manifest, ADR or secret access. The guide explicitly does not claim production rollout, anonymity or Tor. Open gates are listed in the guide: live v3 observation and five consumers, stale research lines, Miniflux SSO bypass merge, gost metrics, Tor E1 leak tests, cluster-wide ADR, and the dangling Forgejo `PROXY_URL`.
