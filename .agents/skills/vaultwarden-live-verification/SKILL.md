---
name: vaultwarden-live-verification
description: "Trigger: verify Vaultwarden after merge, post-merge Vaultwarden checks, vaultwarden-live-verification. Read-only verdicts for the merged workload; no mutation or secret material."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use after Vaultwarden merge for repeatable read-only evidence (W6/W8/W9/W12). Not for CNP authoring, k3d pre-merge validation, datapath diagnosis, live mutation, or owner-only fill/WebAuthn/cutover.

## Hard Rules

- Read-only: no kubectl apply/patch/annotate, port-forward, pod creation, cluster lifecycle, push/PR/merge, or CNP widening.
- Secret: `-o name` only; never read `Secret.data`, key names, values, SOPS or OpenBao payloads.
- `kubectl exec` only in the existing Ready pod; `curl -o /dev/null`; bound calls with `timeout`.
- `302` is code-only until `Location`; never claim `200`. No SKIP/UNAVAILABLE as PASS.

## Decision Gates

| Situation | Action |
| --- | --- |
| Tool/context absent | Probe UNAVAILABLE; no guesses |
| Measured mismatch | FAIL with observed status; no policy edit for green |
| No Relay or verdict window | W12 UNAVAILABLE, not PASS |
| Deny/policy fault | Stop; hand off to `cilium-datapath-debug`; never widen CNP |
| Owner-only gate | Guide only; human executes |

## Execution Steps

1. Run `bash tests/scripts/test-vaultwarden-live-verdicts.sh`: 0 all PASS, 1 measured FAIL, 2 UNAVAILABLE; keep probe lines as evidence.
2. Expected: ESO `vaultwarden-admin` `Ready=True`; `Secret/vaultwarden-admin` by name only; labelled pod `Running`/`Ready=True`; HelmRelease `vaultwarden` `Ready=True` and Released; HTTPRoute `vaultwarden` host `vaultwarden.athanor.local`, `Accepted=True`, `ResolvedRefs=True`; DNS A `192.168.100.241`; anonymous `GET https://vaultwarden.athanor.local/` → `302` code-only; in-pod `GET http://127.0.0.1:8080/api/accounts/revision-date` → `401` on the Ready pod, no port-forward.
3. For W12, capture a bounded (~30 s) `cilium-dbg monitor --type policy-verdict` window during real edge traffic. PASS only with allowed ingress identity; zero verdicts/no Relay = UNAVAILABLE. Record denies and stop.
4. Defer diagnosis to `.agents/skills/cilium-datapath-debug/SKILL.md`; never duplicate its ladder or fingerprints.

## Output Contract

Return per-probe `PASS|FAIL|UNAVAILABLE`, commands with exit codes, observed status only, gaps (W12, `Location`, owner gates). State: no secret read, no cluster mutation.

## References

- `tests/scripts/test-vaultwarden-live-verdicts.sh`
- `docs/conventions/verifier-registry.md`
- `odd/vaultwarden/testing-plan.md`
- `.agents/skills/cilium-datapath-debug/SKILL.md`
