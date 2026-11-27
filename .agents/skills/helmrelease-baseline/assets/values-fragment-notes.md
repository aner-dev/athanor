# Values Fragment Notes

Envelope-safe universals (may set without chart proof, where the chart supports them): `replicaCount` (only where top-level; often nested or absent — check first), `resources` (requests/limits shape), `livenessProbe` / `readinessProbe` (real endpoints, never `enabled: true` theater).

Everything else is chart-verified-only: tenant config, persistence, ingress, service, security contexts, image paths. Resolve each key with `helm show values <chart> --version <pinned>` at the exact pinned version (ADR-065); keys drift between versions, so a bump re-runs the check.

Never assume: no copying keys across charts, no guessing nesting (`replicaCount` vs `replicas` vs `controller.replicas`), no top-level probes where the chart nests them. If `helm show values` lacks the key, it does not exist — drop it.

app-template users: stop here and delegate to the `app-template-workload` skill (it owns that subset); this note covers native charts only.
