# X402 observability unblock
Status: Active. Date: 2026-11-24 (last Status change).
Branch `fix/x402-observability-crds` based on `forgejo/main`.
Lane: L2-L3 local (manifests and docs only; live reconcile after merge).
Risk: none

## Specs

- **S1** "1 hora y media, flux no va a reconciliar, hace otro approach, cambiá"
- **S2** Remove `ServiceMonitor`, `PrometheusRule` and `Probe` from the x402 overlay because `monitoring.coreos.com/v1` does not exist on this cluster.
- **S3** Keep `/metrics` available in the facilitator and document that native scrape/alert objects are deferred until the monitoring CRD plane exists.

## Tasks

- T1 (S1-S3) — Edit `apps/x402-facilitator/base/common/kustomization.yaml`, remove the three unrenderable CRD manifests, update the runbook, and add a static guard. Route: parent inline. Status: done. Commit: pending.
- T2 (S1-S3) — Validate kustomize/kubeconform, open PR, merge, and force Flux reconcile of `layer-05-apps`. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "1 hora y media, flux no va a reconciliar, hace otro approach, cambiá"
- L2 (evidence, 2026-11-24): `kubectl api-resources --api-group=monitoring.coreos.com` returned no resources; `flux get kustomization layer-05-apps` was stuck at `341b3780` with `ServiceMonitor`/`PrometheusRule`/`Probe` dry-run failures. Removed the observability subtree from the x402 base, documented `/metrics` as the only current surface, and extended `tests/scripts/test-x402-testnet-wiring.sh` to reject those CRDs. `validate-kustomize` PASS 287/0 and `validate-kubeconform` PASS 287/0 after the change.
