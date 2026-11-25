---
name: net-probe
description: "Trigger: verify network policy behavior, prove a scrape path, debug pod connectivity, extend the zero-trust smoke matrix. Routes every cluster network probe through the netshoot standard: throwaway labeled pods for policy verdicts, kubectl debug for in-pod inspection, hubble as the verdict."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.1.0"
  status: experimental
  tags: "network-policy,cilium,netshoot,smoke,observability,verification"
---

# Net Probe

## Activation Contract

Any task that needs to prove what the network DOES (not what manifests say)
routes here first: policy-verdict probes, scrape-path proofs, connectivity
debugging, smoke-matrix extensions. Reads `docs/conventions/netshoot-probe-standard.md`
as the authority; never invents probe shapes.

## Hard Rules

- **Identity rule is non-negotiable.** Policy verdict → throwaway pod with
  controlled labels. In-pod inspection → `kubectl debug`. Swapping them is a
  false-green (debug inherits the target's identity).
- **Hubble is the verdict, the probe is the stimulus.** Every FAIL (scripted
  or ad-hoc) pairs with `hubble observe --verdict DROPPED`. A curl timeout
  alone never concludes "policy denied" — `connection refused` and `404`
  mean policy-transparent, workload-broken.
- **Ephemeral or it didn't happen.** `--rm` + cleanup trap, bounded timeouts,
  `dbg-*` naming for ad-hoc. No committed probe manifests; matrix-worthy
  asserts go into `tests/network/zero-trust-smoke.sh` section D (observability)
  or a new section with the same `assert_allow`/`assert_deny` shapes.
- **Reads run live by the agent, pod creation stays user-shell.** The agent
  runs read-only live commands itself (`kubectl get/describe/logs`,
  `hubble observe`, port-forwards); it never claims results it didn't
  observe. Creating test pods (`kubectl run`, ephemeral or not) is a live
  mutation and stays in the user shell — the skill emits exact commands
  for those.
- **Prohibitions inherit the standard.** No privileged, no hostNetwork without
  explicit authorization, no secrets in argv, no workload-label spoofing
  outside the documented vmagent-identity borrow.

## Decision Gates

| Need | Verdict |
|---|---|
| Prove a policy allow/deny? | Throwaway pod carrying the exact selector labels + hubble pairing |
| Prove a scrape path end-to-end? | vmagent `/targets` UP (positive) AND zero hubble drops (negative) — both required, either alone is half a proof |
| Debug "my pod can't reach X"? | `kubectl debug` the pod first (its own DNS/routes/capture), hubble second |
| New recurring probe? | Matrix assert in the smoke script, not a one-off command lost in chat |

## Scrape-Path Proof Procedure (the half-proof trap)

`curl -s http://localhost:8429/targets` via vmagent port-forward gives
per-job UP/DOWN; `0/0` = discovery gap (selector matches nothing),
timeout-DOWN + hubble drops = RED gap, `refused`/`404`-DOWN = workload bug.
Record which of the three — they route to different owners.

## Execution Steps

1. Load the standard + the current smoke matrix before proposing any probe.
2. State what identity the probe carries and which verdict it discriminates.
3. Run read-only live commands directly (get/describe/logs, hubble,
   port-forwards); emit exact user-shell commands for test-pod creation
   (`kubectl run` is a live mutation).
4. On results: verdict + evidence + owner (policy → `design-cilium-policy`,
   workload → owning skill, discovery → scrape owner). Genuine unknowns go
   back to the parent as open questions.

## Output Contract

Return: probe commands issued, observed outputs (pasted, with provenance),
verdict per probe (ALLOW/DENY + what it proves), and follow-ups. Never mark
a network verdict green on static evidence alone.

## Promotion

Experimental: 1st use = the CCNP observability-egress proof that harvested
it. Promote to stable on the 3rd use; demote or merge if contradicted.
