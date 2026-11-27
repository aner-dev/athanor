## fix-forgejo-probe-enrollment — HR Stalled por selector inmutable

Post-merge de PR #410 el `HelmRelease/forgejo` quedó `Stalled/UpgradeFailed`: el chart 17.3.2 mete `deployment.labels` también en `spec.selector.matchLabels`. El pod nunca recibió el label, el probe expira (4.5s) y el HR no reconcilia.

## Specs

- S1: HR status verbatim `Stalled: True | RetriesExceeded | Failed to upgrade after 1 attempt(s)` + `Helm upgrade failed ... Deployment.apps "forgejo-forgejo" is invalid: spec.selector: Invalid value: {... "athanor.io/scrape-target":"pod" ...}: field is immutable`.
- S2: vivo verbatim `probe_success{job="blackbox-forgejo"}=0` con `probe_duration_seconds=4.500457388` (timeout 5s), mientras `up{job="blackbox-forgejo"}=1` y `up{job="forgejo"}=1` con 47 series `forgejo_*`.
- S3: selector vivo verbatim `{"app.kubernetes.io.component":"server","app.kubernetes.io/instance":"forgejo-forgejo","app.kubernetes.io/name":"forgejo"}` — sin `athanor.io/scrape-target`; el pod vivo (`6q9r5`, start 11:09Z) tampoco lo lleva.
- S4: chart 17.3.2 (OCI `code.forgejo.org/forgejo-helm/forgejo`) no tiene knob pod-only: `deployment.labels` → metadata+selector+pod; `deployment.annotations` → metadata; `gitea.podAnnotations` → annotations del pod. Precedente repo para este caso: `postRenderers` kustomize en `infrastructure/controllers/core/storage/longhorn/base/helm-release.yaml:26-45`, bendecido por ADR-022.
- S5: `deployment.labels` en git debe volver a ser idéntico al vivo (solo `app.kubernetes.io/component: "server"` extra) para que el selector renderizado no cambie y el upgrade sea válido.
- S6: mejora diagnóstica independiente: `probe.yaml` `scrapeTimeout: 5s` == module timeout 5s → subir a 10s para distinguir bloqueado (5.0s) de sano (ms).

## Tasks

- [x] T1 (S1,S3,S5) HR: quitar `athanor.io/scrape-target` de `deployment.labels` + agregar `postRenderers.kustomize.patches` con strategic-merge patch solo a `spec.template.metadata.labels` del `Deployment/forgejo-forgejo` (mold longhorn). Ruta: delegated worker. Evidencia: worker 12/12 GREEN + diff revisado por parent.
- [x] T2 (S6) probe: `scrapeTimeout: 5s` → `10s` en `apps/forgejo/base/observability/probe.yaml`. Ruta: mismo worker (una línea, mismo archivo familia). Más fix parent del cross-reference rancio a `deployment.labels`.
- [x] T3 Verificación pre-merge: suite estática (deployment.labels sin scrape-target; patch válido y pod-only; probe timeout 10s; `kubectl kustomize apps/forgejo/base` OK; kubeconform scoped 0 invalid) + PR `fix:` con label `type:bug`. Post-merge (tras merge del humano): HR Ready True sin Stalled, pod nuevo con el label, `probe_success=1`.

## Evidence

- Worker GREEN 12/12: selector-input restaurado, patch pod-only verificado (sin selector/metadata), probe 10s.
- `check-base-integrity.sh`: PASS, head idéntico a forgejo/main pre-commit.
- `validate-kubeconform.sh apps/forgejo`: 6 overlays, 57 valid, 0 invalid, 0 errors.

## Log

- L1 original post-merge verbatim: `$410 mergeado. tira post-merge y deep testing`.
- L2 decisión 2026-11-12: Opción 1 (postRenderers pod-only) + Opción 6 (timeout 10s). Descarta: member-lane CNP (deuda contra doctrina onboarding), recreate con downtime (innecesario habiendo patch), revert (pierde la observabilidad ganada), emergency pod-label (drift).
