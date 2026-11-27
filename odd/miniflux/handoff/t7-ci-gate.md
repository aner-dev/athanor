# T7 handoff — L7 identity contract fixed

- CI run 1351, job 2 `L2+L3 render once (GATE)` failed after 50s with `identity-plane coverage: PASS 86 | FAIL 7 | baselined 6 | NEW 1 | STALE 0`; the only NEW failure was `gate miniflux.athanor.local`.
- Root cause: the new HTTPRoute had no row in `docs/conventions/identity-plane-coverage.md` (and no route inventory entry in `tests/gateway-l7/expected-routes.yaml`). The route itself already carried ExternalAuth and its namespace was granted.
- Added: contract row `miniflux.athanor.local | edge | one-factor | filter added (verify 302 post-merge)` and route inventory entry `miniflux / miniflux.athanor.local / miniflux:8080 / apps/miniflux/base/networking/route-http.yaml`.
- Local rerun: `bash tests/scripts/test-identity-plane-coverage.sh` exit 0 — `PASS 88 | FAIL 6 | baselined 6 | NEW 0 | STALE 0`, with explicit PASS for class/policy pairing, gated rule and ReferenceGrant namespace.
- This is fix attempt 1 of 2 in the CI self-healing budget. Re-run failed jobs only.
