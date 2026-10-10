# Forgejo Runner — Podman Socket Mount & CoreDNS Egress Block

**Date:** 2026-10-09
**Branch:** `feature/forgejo-runner-enhancements-2`
**Status:** Both issues resolved
**Commits:** `15ed6f3` → `32f1dad` → `1860eb6` → `a78dd58`

---

## Issue 1: Podman Socket Not Visible Inside Runner Pod

### Symptom
```
Error: cannot ping the docker daemon. is it running?
failed to connect to the docker API at unix:///run/user/1000/podman/podman.sock
```

### Root Cause
1. **Wrong `app-template` syntax**: Initial attempt used `path` instead of `hostPath` for the hostPath volume type, causing schema validation failure.
2. **Flux not reconciled**: `kubectl apply -f helm-release.yaml` only updated the HelmRelease object; Flux did not regenerate the Deployment until explicitly reconciled.

### Resolution
**File:** `apps/forgejo-runner/base/helm-release.yaml`

```yaml
persistence:
  podman-socket:
    type: hostPath
    hostPath: /run/user/1000/podman
    hostPathType: Directory
    globalMounts:
      - path: /run/user/1000/podman
```

**Force Flux reconciliation:**
```bash
flux reconcile helmrelease forgejo-runner-hr -n forgejo-runner --with-source
```

### Verification
```bash
kubectl get deploy -n forgejo-runner forgejo-runner -o yaml | grep -A 10 volumes
# Should show hostPath volume for podman-socket
```

---

## Issue 2: CoreDNS Cannot Resolve `forgejo.athanor.local` (Cilium Egress Block)

### Symptom
```
Error: unavailable: dial tcp: lookup forgejo.athanor.local on 10.43.0.10:53: server misbehaving
```

### Root Cause
1. **Wrong upstream IP in CoreDNS stub domain**: Initial ConfigMap forwarded to `10.43.174.174` (Service IP) instead of Blocky's actual pod IP `192.168.100.242`.
2. **Cilium default-deny egress**: The `ccnp-coredns-server` policy had an `egress` section, placing CoreDNS in default-deny mode. Blocky runs as a pod in the `blocky` namespace, classified as `cluster` (not `world` or `host`). Since only `toEntities: [world, host]` was allowed, DNS queries to Blocky were dropped.

### Resolution

**File:** `infrastructure/controllers/core/networking/cilium/production/configmaps/coredns-configmap.yaml`

```yaml
athanor.local:53 {
    errors
    cache 30
    forward . 192.168.100.242
}
```

**File:** `apps/forgejo-runner/base/helm-release.yaml` — Removed `hostAliases` workaround (stub domain now provides resolution).

**File:** `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml` — Added granular `toEndpoints` rule (already present in commit `7b11d58`):

```yaml
egress:
  # Forward DNS queries to Blocky (local resolver)
  - toEndpoints:
      - matchLabels:
          io.kubernetes.pod.namespace: blocky
          app.kubernetes.io/name: blocky-blocky
    toPorts:
      - ports:
          - port: "53"
            protocol: UDP
          - port: "53"
            protocol: TCP
```

### Verification
```bash
# From CoreDNS pod
kubectl debug -it coredns-xxx -n kube-system --image=nicolaka/netshoot --target=coredns
nslookup forgejo.athanor.local 192.168.100.242
dig @127.0.0.1 forgejo.athanor.local

# Hubble for policy drops
hubble observe --namespace blocky --verdict DROPPED -f
hubble observe --namespace kube-system --verdict DROPPED -f
```

---

## Key Learnings

| Topic | Lesson |
|-------|--------|
| **Flux + HelmRelease** | `kubectl apply` on a HelmRelease does **not** update the generated Deployment. Flux must reconcile the HelmRelease for changes to propagate. |
| **app-template hostPath** | Chart expects `hostPath` (not `path`) for hostPath volumes. Use `hostPathType: Directory` (or `Socket`/`DirectoryOrCreate`). |
| **Cilium default-deny** | When a policy defines `egress`, any destination not explicitly allowed is denied. Pods in the cluster do **not** automatically fall under `world` or `host`. |
| **Least Privilege** | `toEntities: cluster` would work but violates POLP. Granular `toEndpoints` with specific labels is correct. |
| **Debugging** | `kubectl debug` with `nicolaka/netshoot` is effective for in-pod network debugging. `hubble observe --verdict DROPPED` is definitive for policy drops. |
| **Stub domain vs hostAliases** | Stub domain in CoreDNS is the correct GitOps approach; `hostAliases` is a brittle workaround. |

---

## Decisions Summary

| Decision | Rationale |
|----------|-----------|
| Use `hostPath` for Podman socket | Only way to mount a Unix socket from host into pod. `emptyDir` creates empty directory; `custom` with `volumeSpec` is alternative but `hostPath` is first-class in `app-template`. |
| Force Flux reconciliation | `kubectl apply` alone does not trigger Flux to regenerate Deployment. |
| Granular `toEndpoints` for Blocky | Preserves POLP. `toEntities: cluster` would be too broad. |
| Keep `ccnp-global-dns-egress` unchanged | Its purpose: allow all workloads to reach CoreDNS. Not to govern CoreDNS's own egress. |
| Document in TIL, not ADR | Implementation correction, not a new architectural decision. |

---

## Files Changed

- `apps/forgejo-runner/base/helm-release.yaml` — Podman socket hostPath, removed hostAliases
- `infrastructure/controllers/core/networking/cilium/production/configmaps/coredns-configmap.yaml` — Correct stub domain IP
- `infrastructure/controllers/core/networking/cilium/production/configmaps/kustomization.yaml` — ConfigMaps inclusion
- `infrastructure/controllers/core/networking/cilium/production/kustomization.yaml` — Include configmaps + network policies
- `odd/tasks/forgejo-runner-enhancements.md` — Updated checklist

---

## Related ADRs

- **ADR-040**: Cilium Namespace-Prefixed matchLabels
- **ADR-045**: Kustomization as SSOT for Labels
- **ADR-053**: ADR Lifecycle
- **ADR-061**: Cilium Network Policy Conventions