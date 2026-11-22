# T4 handoff — live k3d result

- Loop: `mise run k3d:loop all` with explicit rootful socket env (job-3, 32m38s).
- Stage 1 `k3d:up`: PASS — cluster `feat-miniflux` created, dedicated kubeconfig, Cilium 1.20.4 installed.
- Stage 2 `cilium status --wait`: PASS.
- Stage 3 CNP gate: `cilium-dbg preflight validate-cnp` -> `All CCNPs and CNPs valid!`, including `miniflux/miniflux-cnp` and `miniflux/miniflux-gost-cnp`.
- Stage 4 connectivity suite: SIGNAL, not gate. 27 failures, all `curl` exit 28 (`Resolving timed out` / DNS-egress to one.one.one.one and k8s.io), not the older 2-signature baseline and not a policy verdict. Harness defect fixed in PR #795 so this no longer fails a lane.
- Stage 4 loop failure propagated only because the old harness gated on the informational suite; `down` ran and deleted the session-created cluster cleanly (verified empty cluster list). No teardown owed.
- Stage 5 SOPS: not applicable — this workload uses ESO/OpenBao, not SOPS manifests.
- Covered S4-S6 as far as the disposable lane can: CNP semantics green, proxy/SSRF live proof still deferred (no Tor chain, no live feed probe).
