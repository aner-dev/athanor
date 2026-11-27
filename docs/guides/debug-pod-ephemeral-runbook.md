# Ephemeral Privileged Debug Pod — Usage and Disposal Runbook

Contract: **ephemeral by design**. A standing privileged pod is a different
proposal and is NOT authorized (ADR-112, Proposed). Every session ends with
DELETE.

The reference manifest (`debug-pod-ephemeral-reference.yaml`, same directory)
is never Flux-reconciled — it lives under `docs/guides/`, never under
`apps/`, `clusters/`, `infrastructure/` or `tofu/`.

## 1. Create on demand

```sh
kubectl -n kube-system apply -f docs/guides/debug-pod-ephemeral-reference.yaml
kubectl -n kube-system wait --for=condition=Ready pod/net-debug-ephemeral --timeout=60s
```

## 2. Drive via kubectl exec (no tty-ticket problem, k8s-audited)

The agent drives the pod with non-interactive exec only:

```sh
kubectl -n kube-system exec net-debug-ephemeral -- ss -tnp
kubectl -n kube-system exec net-debug-ephemeral -- iptables-save -c
kubectl -n kube-system exec net-debug-ephemeral -- bpftool net show
kubectl -n kube-system exec net-debug-ephemeral -- conntrack -L
```

Preferred triage order follows the `gateway-upstream-triage` skill: EDS, then
per-curl counter delta, fresh-sport conntrack watch, filtered monitor,
`ss -tnp` owner check, `iptables-save -c` counters, `ip route get ... iif`
(never bare `from`), bpftool generations check.

## 3. Writes stay human-gated

Read commands run freely inside the session. Every **disruptive or mutating**
command (iptables write, tc change, bpf map update, sysctl, restart) requires
an explicit per-operation human order first — the pod is root-equivalent
access through k8s RBAC; it relocates trust and audit, it does not reduce it.

## 4. DELETE on close (mandatory)

```sh
kubectl -n kube-system delete pod net-debug-ephemeral
kubectl -n kube-system get pod net-debug-ephemeral
```

The second command must return `NotFound`. If it does not, the session is not
closed. Never leave the pod standing "for next time".
