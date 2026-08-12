# stakater's annotation in stakater's pod? NO
- **do not add Reloader annotations to Reloader’s own deployment.**

### Why Adding It to Reloader Itself Is Bad Practice

1. **Circular Dependency & Self-Termination**: If Reloader updates its own mounted Secret or ConfigMap and triggers a rollout on itself while processing events, it can interrupt its own internal reconciliation loop mid-flight.
    
2. **Flag-Based Configuration**: Reloader’s operational settings (like `watchGlobally`, `reloadStrategy`, logging) are configured via CLI flags in `spec.template.spec.containers.args` managed by Helm/Flux, rather than dynamic runtime ConfigMaps mounted into its containers.
    
3. **FluxCD Already Handles HelmRelease Rollouts**: In a GitOps workflow on `athanor`, changes to Reloader’s values or configurations are committed to Git. FluxCD detects the manifest changes and triggers a clean upgrade or rollout for you automatically.
4. 
