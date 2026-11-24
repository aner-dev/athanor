# T3 handoff — ESO projection and bootstrap env

- Added apps/miniflux/base/security/external-secret.yaml: ExternalSecret miniflux-admin projecting ADMIN_USERNAME and ADMIN_PASSWORD from k8s/miniflux/miniflux properties.
- Added env to Miniflux container: CREATE_ADMIN=1, ADMIN_USERNAME and ADMIN_PASSWORD via secretKeyRef to miniflux-admin.
- Registered the ExternalSecret in apps/miniflux/base/kustomization.yaml.
- Comment records that CREATE_ADMIN is one-shot and should be removed in a follow-up after first successful boot.
- No secret values in repo.
