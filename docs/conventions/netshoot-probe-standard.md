# Netshoot Probe Standard

How network probes run against this cluster: throwaway `nicolaka/netshoot`
pods for policy-matrix testing, `kubectl debug` for in-pod inspection.
Never the reverse.

## The Identity Rule (read this first)

A probe tests the policy identity it carries — nothing else.

- **Policy matrix → throwaway pod with controlled labels**
  (`kubectl run --labels=...`). You choose exactly which labels the endpoint
  gets, so you test exactly the selector you mean. Pod identity is the instrument.
- **`kubectl debug` ephemeral container → in-pod inspection only**
  (resolv.conf, routes, tcpdump in the target's namespace). It INHERITS the
  target's identity, so it can never prove a policy verdict about another
  identity. Debugging with `kubectl debug` and concluding "the network works"
  is the classic false-green.

## Naming

- Scripted matrix pods: `zt-smoke-<namespace>-*` (see `run_probe` in
  `tests/network/zero-trust-smoke.sh`).
- Ad-hoc human probes: `dbg-<purpose>-*` (e.g. `dbg-vmagent-8080`).
- Never reuse a workload's app labels except the documented vmagent-identity
  borrow below; never use a bare `tmp-shell` (untraceable in hubble).

## Image

- `nicolaka/netshoot` (upstream: 11k stars, Cilium-maintainer-owned, three
  documented k8s modes + `kubectl-netshoot` plugin). Override via
  `IMAGE=` env when a digest pin is required for reproducible runs.
- Real container argv only (`nslookup`, `curl`, …). Shell functions from the
  calling script do not exist inside the probe — see `json_arr` + `--overrides`
  pattern in the smoke script.

## Lifecycle

- Always `--rm` plus a cleanup trap (`kubectl delete pod --ignore-not-found`
  on EXIT) — a killed `kubectl` leaves the pod behind otherwise.
- Bound every run: `timeout` around `kubectl`, `-m` on every curl,
  `KUBECTL_TIMEOUT` default 180s. Probes against DENIED targets hang until
  timeout by design; unbounded hangs are a fallen-over run, not a signal.

## PodSecurity

Namespaces enforcing `restricted` (forgejo) reject netshoot's root default.
Use the strategic-merge `--overrides` patch (UID 1000, seccomp RuntimeDefault,
drop ALL — see `PSS_RESTRICTED_OVERRIDES`): restate the FULL container
(name+image+command) because `--overrides` replaces lists wholesale and a
securityContext-only delta wipes the image.

## Expected Signals

- ALLOWED = command exit 0. Any HTTP response counts — even 4xx proves L4
  (document the code you actually see; `404` on longhorn `:9500/v1/metrics`
  is a workload path bug behind an open policy, not a policy verdict).
- DENIED = curl timeout / connection refused / policy drop (typically exit 28
  with `-m 5`). `connection refused` means L4 reached a dead port — policy
  transparent, workload missing. Only hubble `Policy denied` means policy.
- Every FAIL attaches `hubble observe --verdict DROPPED --since 5m`
  (see `attach_hubble`). The probe is the stimulus; hubble is the verdict.

## Probe reliability

Three rules, all earned by reading a silence as a measurement:

1. **For evidence, never `kubectl run -i`.** Create the Pod from a manifest,
   `kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/<name>`, then
   read `kubectl logs <name>` — `-i` intermittently returns nothing, and that
   empty output reads as a result.
2. **Verify the pod you are probing still exists and is the one you measured.**
   A rescheduled pod's old name returns silence, which reads as an empty
   result.
3. **An empty read is never a negative measurement.** No output is not
   "denied", not "no route", not "no verdict": re-measure before concluding
   anything.
4. **For a missing HTTP header, probe from the SAME client that failed.**
   A controlled `POST` with an explicit `Upgrade: tailscale-control-protocol`
   returns `400` (header arrived, payload garbage) vs `500` + app warning
   (header stripped). A probe from a different host/path gave a false
   positive in this lane. Always name the originating device in the evidence.

## Prohibitions

- Never `--privileged`. Never `hostNetwork` except node-debug with explicit
  user authorization (and then only `kubectl debug node/<name>`).
- Never put secrets, tokens, or credentials in probe argv (they land in pod
  specs, shell history, and logs).
- Never commit a probe pod manifest. Probes are ephemeral by definition;
  anything checked in belongs in `tests/network/` as a matrix assert.
- vmagent-identity borrow (labels `app.kubernetes.io/name=vmagent` in
  `victoriametrics`, section D of the smoke matrix) is test-only identity
  borrowing: the probe carries no `scrape-target` label so VMAgent never
  selects it, and `--rm` removes it. Never ship such labels in manifests.

## Matrix Discipline (`tests/network/zero-trust-smoke.sh`)

- Sections A–C: DNS-everywhere, default-deny, S3 dual-conjunct.
- Section D: observability gate — vmagent-identity ALLOWs to pinned
  scrape ports (`:8080` vmalert, `:9500` longhorn, `:8428` vmsingle) plus one
  DENY proving the ingress still excludes non-vmagent sources.
- Run twice post-reconcile (`--cycle 1`, `--cycle 2`); both green. Baseline
  (pre-reconcile) FAILs are informational — they record the gap, they do not
  block.
