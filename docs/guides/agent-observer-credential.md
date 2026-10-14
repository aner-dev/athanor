# Agent Observer Credential (ADR-080)

How a human hands an AI agent session read-only eyes without admin hands.
The credential is per-session, expiring, and NEVER enters the repo.

## Mint (human shell, per session)

```bash
kubectl create token agent-observer -n kube-system --duration=8h
```

## Assemble (outside the repo)

```bash
kubectl config set-credentials agent-observer --token=<TOKEN> \
  --kubeconfig ~/.kube/agent-observer.yaml
kubectl config set-cluster athanor \
  --server=https://<APISERVER>:6443 \
  --certificate-authority=/etc/rancher/k3s/server/tls/server-ca.crt \
  --kubeconfig ~/.kube/agent-observer.yaml
kubectl config set-context agent-observer@athanor \
  --cluster=athanor --user=agent-observer \
  --kubeconfig ~/.kube/agent-observer.yaml
kubectl config use-context agent-observer@athanor \
  --kubeconfig ~/.kube/agent-observer.yaml
```

Hand the sandbox `KUBECONFIG=~/.kube/agent-observer.yaml` (env var or flag),
never the file content in chat, never a copy under the repo root.

## Verify the bounds (before trusting it)

```bash
KUBECONFIG=~/.kube/agent-observer.yaml kubectl auth can-i --list | head -20
KUBECONFIG=~/.kube/agent-observer.yaml kubectl get secrets -A  # must FAIL
KUBECONFIG=~/.kube/agent-observer.yaml kubectl exec -n kube-system <pod> -- ls  # must FAIL
```

If any of the must-FAILs succeed, the binding is wrong — stop and fix the
ClusterRole before any agent session uses it.

## Revoke

Expiry is automatic (8h). Early revocation: delete the ClusterRoleBinding
(or the ServiceAccount); outstanding tokens die with it on next validation.

```bash
kubectl delete clusterrolebinding agent-observer-reader
```

## Never rules

- NEVER commit a token, a kubeconfig, or a CA excerpt under the repo
  (no `*.kubeconfig`, no `token:` literals, no `~/.kube` copies in worktrees).
- NEVER widen verbs for convenience (`watch`/`exec`/`portforward` stay out;
  a debug need is a new human decision, not a standing grant).
- NEVER reuse a token across sessions — mint fresh, let the old one die.
