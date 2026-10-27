# Failure modes: bao preflight, PSS shapes, flux cascade

## Bao preflight 403 shape

- Symptom: 403 on `sys/internal/ui/mounts` when probing KV sub-paths.
  Meaning: the probed path lacks its `secret/` mount — a mount-scope
  miss, not a dead server. Do NOT retry with wider reads.
- Use the `-mount=secret` form to scope the call to the KV-v2 mount
  that backs the ESO contract.
- Chain: tunnel (port-forward/socat) → auth (role/token, least privilege)
  → scoped `kv get`. Never print tokens or secret values at any step;
  verify by effect (ESO SecretSynced, pod consumes the value).

## PSS admission shapes

Match the refusal to a shape, then apply the known precedent:

| Shape | Fix precedent |
| --- | --- |
| `restricted` + seccomp required | Add seccompProfile + drop-all capabilities (otel precedent) |
| `baseline` + hostPath volume denied | Move off hostPath or justify exception (node-exporter precedent) |
| `privileged` / host-reader denied | Narrow to host-reader role with explicit read-only mounts (node-exporter precedent) |

Do not weaken the namespace policy to fit the workload; shape the
workload to the least-privilege precedent.

## Flux cascade pattern

Reconcile in source-fetch → layer-push order:

1. Source (GitRepository/OCIRepository/Bucket) fetches first.
   Effect: source Ready before anything downstream is blamed.
2. Push layers in dependency order (infra before workloads).
3. Escape hatch for a terminal release blocking the cascade:
   `flux suspend hr <terminal-release>`, let the rest reconcile,
   fix, then `flux resume hr <terminal-release>`.
   Suspending is scoped to the named release, never global.
