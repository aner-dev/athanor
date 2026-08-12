# preupgradeJob
**I do not need to create a `Job` resource yourself.**

When you set `preUpgradeChecker.jobEnabled: false`, you are simply telling the Helm engine: _"Skip spawning the temporary pre-upgrade check Job during rendering."_

### What Happens Behind the Scenes

1. **When `true` (Default):** Helm renders a temporary Kubernetes `Job` resource (`longhorn-pre-upgrade-...`). This job runs short verification scripts before the rest of Longhorn applies.
    
2. **When `false`:** Helm skips rendering that `Job` manifest entirely. The release applies Longhorn Manager, CSI drivers, and UI directly.
    

Because this pre-check is completely optional, **disabling it does not require you to supply a replacement manifest.**

### Why Disabling It is Good for GitOps (FluxCD)

In a GitOps engine like FluxCD or ArgoCD, Helm hooks and pre-installation jobs create two distinct operational headaches:

- **ServiceAccount Deadlocks:** On a fresh install, the pre-upgrade job often attempts to run before the `ServiceAccount` and `RBAC` roles in the same chart have been reconciled, causing the job to fail with a `forbidden` error.
    
- **Reconciliation Stalls:** GitOps controllers expect declarative states. If a Helm hook `Job` hangs or takes too long to pull its image, Flux will mark the entire `HelmRelease` as failed/stalled.
- 
