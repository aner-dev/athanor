# Fix cluster DNS — CoreDNS to Blocky egress

## Objective
Restore in-cluster DNS so `GitRepository/flux-system` (and everything else) resolves `*.athanor.local` again.

## Problem
- CoreDNS forwards `athanor.local` to Blocky LB `192.168.100.242:53`, but live `ccnp-coredns-server` allows 53/UDP+TCP only to `world`/`host`. Blocky pod IP is `cluster`, not world → egress POLICY_DENIED (hubble drop 133, UDP 10.42.41.106→10.42.178.108:53).
- The granular Blocky `toEndpoints` rule exists in local main (`5b71c07`) but Forgejo/main applied revision (`961d77ba`) predates it — local main is 3 commits ahead, never pushed. Flux never saw the fix.
- Minor: Blocky rule uses bare matchLabels keys while the same file's global rule uses `k8s:` prefix (ADR-040 mandates namespace-prefixed).

## Why
DNS down = Flux source can't list remote = GitOps frozen. SSH fix earlier is proven (READY True at 961d77ba) and independent.

## Scope
- `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` (normalize Blocky rule to `k8s:` prefix)
- NO live `kubectl patch` of CCNPs: GitOps must deliver it (Fire-and-forget live patches would be reverted).
- Push to Forgejo + Flux reconcile = user publishing decision, not mine.

## Constraints
- No Tofu, no secret reads, no retrievable-value prints (fingerprints/hashes only).
- No push/PR/merge by me. Work-unit commits on `fix/dns`, no push.

## Tasks
- [ ] T1 — Normalize Blocky egress rule keys to `k8s:` prefix — route: inline (1 mechanical file, skill design-cilium-policy loaded)
- [ ] T2 — Validate (kubeconform + dry-run) and work-unit commit — route: inline
- [ ] T3 — User pushes/PRs to Forgejo; then verify Flux layer-02 applies CCNP, DNS recovers, GitRepository READY — route: pending user

## Acceptance
- Live `ccnp-coredns-server` shows 3 egress rules incl. Blocky 53/UDP+TCP.
- `nslookup forgejo.athanor.local` from a pod in flux-system resolves.
- `flux get sources git -A` → flux-system READY True with revision newer than 961d77ba.

## Checks
- `kubectl get ccnp ccnp-coredns-server -o jsonpath='{.spec.egress}'`
- `kubectl run tmp-dns --rm -i --restart=Never --image=busybox:1.36 -n flux-system -- nslookup forgejo.athanor.local`
- `flux get sources git -A`

## Progress
- 2026-10-09: 3 parallel explore scouts (DNS path, policy audit, upgrade trace) + Engram siblings #352/#358 reused. Evidence: hubble POLICY_DENIED egress; `git show 961d77ba` lacks rule; `git merge-base` proves Forgejo behind local main.
- 2026-10-09 T1 DONE: Blocky rule keys normalized to `k8s:` prefix (ADR-040 + same-file convention).
- 2026-10-09 T2 DONE: validation — kubeconform has no Cilium schemas (reported, not blocking); `kubectl apply --dry-run=server` accepts both CCNPs; single Git source (no dup).
- Siguiente: T3 push/PR del usuario a Forgejo, luego verificar.
- Follow-ups (out of scope): duplicate `blocky-cnp` in keda base; codeberg fallback GitRepository without secretRef.

## Delivery
- Forecast: <20 lines. Single PR with the SSH fix series or standalone — user decides.
