# Gateway NodePort residue — enforce ADR-103 on Gateway LBs

Post-merge verification of #237 confirmed ADR-050 live (both Gateways are
`LoadBalancer` on `.240`/`.241`), but both generated Services still carry
allocated node ports — the same residue class ADR-103 / `lb-over-nodeport.md`
already removed from `headscale-plaintext` (`:30443`). The CRD supports the
fix natively. Two-line change, then prove the ports are gone.

Status: Closed. Date: 2026-10-31 (last Status change).
Superseded-by: n/a. Closed by: PR #242 (field) + PR #244 (delivery wiring); S3 PASS 2026-10-31 — Services on .240/.241 WITHOUT :3xxxx mappings, CRs gen 2 WITH the field, ACCEPTED True.

Branch `fix/gateway-nodeports` from `forgejo/main` `b3970942`. Delivery: `single-pr`. Test runner: `none (manifest-only CR change; checks are L2 render + L3 schema GATE in CI + post-merge live read S3)`.
Lane: `L2-L3 local` (CR instance change, values-like — no new workload, no policy authorship; behavioral proof is the post-merge live read in S3).

## Problem

Live `kubectl get svc -n kube-system` (2026-10-31, read-only) shows the
generated Gateway Services with node-port allocations on top of their VIPs:

- `cilium-gateway-external-gateway`: `LoadBalancer 192.168.100.240 80:31997/TCP,443:31944/TCP`
- `cilium-gateway-internal-gateway`: `LoadBalancer 192.168.100.241 80:31689/TCP,443:31172/TCP,2222:31890/TCP,9444:32357/TCP`

`docs/conventions/lb-over-nodeport.md` requires `allocateLoadBalancerNodePorts:
false` explicitly on LBs ("Cilium LB IPAM keeps a NodePort allocation
otherwise"), and ADR-103 decision item 1 sets it "unless node ports are
explicitly wanted". Nothing wants them: repo-wide grep for all six ports
(`31997|31944|31689|31172|31890|32357`) returns zero matches; LAN consumers
use VIPs, node consumers use ClusterIPs (ADR-083). The current
`gatewayclassconfig.yaml` sets only `spec.service.type: LoadBalancer`.

## Specs

- **S1** Set `spec.service.allocateLoadBalancerNodePorts: false` on BOTH `cilium-internal-config` and `cilium-external-config` in `infrastructure/controllers/core/networking/cilium/base/networking/gateways/gatewayclassconfig.yaml`, changing nothing else. Check: applied CRs contain the field; both Gateway Services reconcile without node-port mappings.
- **S2** (constraint) `type: LoadBalancer`, VIPs `.240`/`.241`, ports, `externalTrafficPolicy` and all other fields stay exactly as today; no new VIP, no consumer migration. Check: `git diff` shows only the two added lines; repo grep for the six removed node ports stays empty; L2 render + L3 schema GATE green.
- **S3** (acceptance, post-merge live read-only) `kubectl get svc -n kube-system` shows both `cilium-gateway-*-gateway` as `LoadBalancer` with their VIPs and `PORT(S)` WITHOUT `:3xxxx/TCP` mappings; `kubectl get ciliumgatewayclassconfig` shows both ACCEPTED True; `check-base-integrity.sh --base forgejo/main --all` PASS. Field support verified pre-work: CRD `ciliumgatewayclassconfigs.cilium.io` v2alpha1 `spec.service` properties include `allocateLoadBalancerNodePorts` ("Sets the Service.Spec.AllocateLoadBalancerNodePorts in generated Service objects", boolean).

## Tasks

- T1 [x] S1 — Add the two lines to `gatewayclassconfig.yaml`. Route: inline (single manifest file, values-like). Evidence: commit to record; L2/L3 scoped PASS, render shows field on both configs, diff = 2 added lines.
- T2 [x] S2-S3 — L2/L3 local pre-checks, base integrity, push to `forgejo`, open PR (`type:bug` per `fix/` prefix), report live-read results post-merge. Route: inline. Evidence: PR #242 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/242), base-integrity PASS at tip, scoped L2/L3 PASS. S3 live read pending post-merge (Flux reconciles main only).

## Log

- L1 (user, verbatim, 2026-10-31): "#237 mergeado. Tira un post-merge workflow para verificar, quiza encontramos otro fallo distinto que requiere otro worktree."
- L2 (decision, 2026-10-31): user authorized evaluation-then-ODD ("si solo necesitas evaluacion tira el explore y/o analisis que necesites ahora para capturar la informacion necesaria. Si tenes todo para un ODD hace el 'wts -c' y commit del ODD que yo ejecuto"). Evidence captured before writing: CRD schema lists the field (cluster read 2026-10-31); live node-port allocations listed in Problem; repo grep for the six ports = zero matches; both GatewayClassConfigs ACCEPTED True, v2alpha1. Residual risk noted, not blocking: dropping the allocations breaks any undocumented nodeIP:highport consumer — mitigated by the empty grep + VIP/ClusterIP being the only documented paths.
- L3 (closeout, 2026-10-31): S3 PASS after #244 (merged 484abc9e): live CRs gen 2 WITH `allocateLoadBalancerNodePorts: false`, Services `.240` 80/443 + `.241` 80/443/2222/9444 with NO node-port mappings. This doc's own change was correct; delivery failed (orphan, fixed by gateway-config-wiring). Status -> Closed.
