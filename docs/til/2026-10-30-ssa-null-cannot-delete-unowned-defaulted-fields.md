# SSA null cannot delete an unowned API-defaulted field

## Context

Grafana HelmRelease (chart 13.2.7) needed `strategy.type: Recreate` (RWO
single replica). The pre-merge release ran RollingUpdate; the chart renders
`strategy` via `toYaml` with no `rollingUpdate` stanza. Flux upgrades via
server-side apply, so the stale `rollingUpdate` survived and
`Recreate + rollingUpdate` is rejected by validation. The textbook fix —
`rollingUpdate: null` (SSA deletion directive) — was applied, verified
present in the live HelmRelease spec, and proven rendered by
`helm template`. The upgrade failed identically anyway.

## Surprise

`kubectl get deploy … -o jsonpath='{.metadata.managedFields}'` showed
`helm-controller` owns `strategy` but **nobody owns `rollingUpdate`**:
the field was injected by API defaulting (kube-controller-manager,
recorded as a plain `Update` with no field ownership), not by any SSA
applier. SSA `null` only deletes fields the applier **owns**; against an
unowned defaulted field it is silently ignored — the field stays,
validation still fails, and nothing in the error tells you the delete
was a no-op.

## Next time

Two-step ownership maneuver, all declarative, zero live surgery:

1. Apply the field with **explicit values** under the current type
   (semantically a no-op) — this transfers SSA ownership to your manager.
2. Then flip the type and set the field to `null` — now it deletes an
   owned field.

Concrete shape that worked here (Deployment strategy):

```yaml
# Step 1 — take ownership (lands with the rest of the release):
deploymentStrategy:
  type: RollingUpdate
  rollingUpdate:
    maxSurge: 0
    maxUnavailable: 1
# Step 2 (follow-up, once step 1 is live) — delete the owned field:
deploymentStrategy:
  type: Recreate
  rollingUpdate: null
```

Caveat: step 1 with `maxSurge: 0` behaves like Recreate (kill-then-make),
which is exactly what you want on RWO single-replica — no surge pod can
attach the volume anyway. And `rollingUpdate: {}` (empty, non-null) does
NOT help: validation rejects on presence, not content.

Field note: an apiserver that assigned defaulted fields to the defaulter
in `managedFields` would have made this a five-minute diagnosis instead
of a failed-PR discovery. When an SSA delete no-ops, read
`managedFields` before blaming your manifest.
