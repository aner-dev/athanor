# Wire GatewayClassConfig into Flux build (follow-up: gateway-nodeports S3 FAIL)

Post-merge S3 of `odd/tasks/gateway-nodeports.md` (PR #242, merged as
`349e9a03`) FAILED: both Gateway Services still carry node-port mappings
because `gatewayclassconfig.yaml` is ORPHANED from Flux's build —
`networking/kustomization.yaml` (what `layer-02-controllers-core` builds)
lists the four Gateway/GatewayClass files individually but NOT the
`CiliumGatewayClassConfig` file; `gateways/kustomization.yaml` (which does
list it) is referenced by nothing. Live CRs sit at `generation: 1` with
`allocateLoadBalancerNodePorts: <none>`. One-line wiring fix, then prove
Flux delivers the field.

Status: Closed. Date: 2026-10-31 (last Status change).
Superseded-by: n/a. Predecessor: `odd/tasks/gateway-nodeports.md` (S3 FAIL, root cause here).

Branch `fix/gateway-config-wiring` from `forgejo/main` `349e9a03`. Delivery: `single-pr`. Test runner: `none (manifest-only wiring change; checks are L2 render + L3 schema GATE in CI + post-merge live read S3)`.
Lane: `L2-L3 local` (kustomization wiring, values-like — no new workload, no policy authorship; behavioral proof is the post-merge live read in S3).

## Problem

Live state post-#242 (2026-10-31, read-only): `cilium-gateway-external-gateway`
still `80:31997/TCP,443:31944/TCP` on `.240`; `cilium-gateway-internal-gateway`
still `80:31689/TCP,443:31172/TCP,2222:31890/TCP,9444:32357/TCP` on `.241`.
All Flux layers Ready=True at `349e9a03`, yet both `CiliumGatewayClassConfig`s
show `generation: 1` and no `allocateLoadBalancerNodePorts` field.

Repo evidence (2026-10-31): `rg gatewayclassconfig --glob *.yaml` (minus
`odd/`) hits ONLY `gateways/kustomization.yaml:6`; nothing references
`gateways/kustomization.yaml` itself. The parent
`infrastructure/controllers/core/networking/cilium/base/networking/kustomization.yaml`
enumerates `gateways/external/*` + `gateways/internal/*` file by file and
omits the config. Live CRs also carry operator-defaulted fields absent from
the repo file (`externalTrafficPolicy: Cluster`,
`loadBalancerSourceRangesPolicy: Allow`) plus a `kubectl last-applied`
annotation — created out-of-band 2026-08-29, never Flux-managed.

Lesson from predecessor: scoped `validate-changed.sh` rendered the nearest
ancestor kustomization (`gateways/`, which includes the file) — NOT what Flux
builds — so a green L2/L3 hid the orphan. This task adds the delivery-path
check: the file must be reachable from the layer root Flux builds.

## Specs

- **S1** Add `- gateways/gatewayclassconfig.yaml` to `resources:` in `infrastructure/controllers/core/networking/cilium/base/networking/kustomization.yaml`, changing nothing else. Check: `kustomize build` of the layer root (and the scoped validators) includes both `CiliumGatewayClassConfig` documents WITH `allocateLoadBalancerNodePorts: false`; post-merge live CRs show the field with `generation > 1`.
- **S2** (constraint) No other manifest changes; Gateway/GatewayClass/CNP/route files untouched; diff = this doc + one added line. Check: `git diff` shows only those; L2 render + L3 schema GATE green; `check-base-integrity.sh --base forgejo/main --all` PASS. Delivery-path check: `rg` proves the file is reachable from `infrastructure/controllers/core` via kustomization references.
- **S3** (acceptance, post-merge live read-only) Both `CiliumGatewayClassConfig`s ACCEPTED True WITH `allocateLoadBalancerNodePorts: false`; both `cilium-gateway-*-gateway` Services WITHOUT `:3xxxx/TCP` mappings (same VIPs/ports). OPEN QUESTION (no assumption): if the flag does not release EXISTING allocations, the Cilium-generated Services need delete-recreate — a live mutation requiring explicit user authorization, tracked as follow-up, never done silently in this task.

## Tasks

- T1 [x] S1-S2 — Wire the one line, delivery-path check, L2/L3 local pre-checks, base integrity. Route: inline (single kustomization file, values-like). Evidence: layer-root `kustomize build infrastructure/controllers/core` (what Flux builds) contains both CRs WITH `allocateLoadBalancerNodePorts: false`; scoped L2/L3 PASS (14 valid/0 invalid); commit to record.
- T2 [x] S2-S3 — Push to `forgejo`, open PR (`type:bug` per `fix/` prefix), stop for user merge. S3 live read runs post-merge (Flux reconciles main only). Route: inline. Evidence: PR #244 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/244), mergeable yes, 11 checks pending at open. STOPPED for user merge per worktree skill §6.

## Log

- L1 (user, verbatim, 2026-10-31): "abrí el follow up con 'wts -c' y ejecutá con gentle-ai worker sub-agent de punta a punta, crea PR -> mergeo -> post-merge verify."
- L2 (decision, 2026-10-31): no worker-subagent mechanism exists in this session (no subagent tool; `gentle-ai` CLI 4.3.1 has no `worker` command) — executing inline instead; the change is a one-line values-like wiring, inline route per ODD anyway. `wts -c` read as `wt switch --create`. New branch has no upstream → private (update-strategy rule 4). Merge stays user-owned per worktree skill §6: worker opens PR, user merges, post-merge verify after user confirms.
- L3 (closeout, 2026-10-31): PR #244 merged as 484abc9e; all layers Ready=True at new rev; S3 PASS — CRs gen 2 WITH field, Services without :3xxxx (same VIPs/ports/ClusterIPs). F3 answered: flag released existing allocations, no Service recreate needed. Status -> Closed.
