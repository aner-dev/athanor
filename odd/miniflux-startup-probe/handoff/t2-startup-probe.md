# T2 handoff — startup probe

- Added custom startupProbe on /health:8080 with periodSeconds 10, timeoutSeconds 5, failureThreshold 30 (300s window).
- Liveness/readiness unchanged; Kubernetes suppresses them until startup succeeds.
- Precedent: apps/suggest/base/helm-release.yaml:154-163 and apps/routing/base/helm-release.yaml:68-77.
- No live patch, no migration command, no secret values.
