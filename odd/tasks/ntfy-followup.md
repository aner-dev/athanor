# ntfy follow-up — runtime runbook (post-merge, post-reconcile)

Parent track: `odd/tasks/ntfy-fix.md` (branch `fix/ntfy`). This file fulfills the
"exact runbook" reference in commit `0e766e4`. All steps below are RUNTIME actions
against the live cluster — no manifest changes in the fix track except where noted.
Do NOT apply blindly; verify each probe before moving on.

## 0. Preconditions

- `fix/ntfy` merged; Flux reconciled the `ntfy` namespace (it never existed before).
- `probe_success{job="blackbox-ntfy"}==1` and `up{job="ntfy"}==1` checked first —
  if either is red, stop: the problem is deploy/policy, not auth.

## 1. Provision ntfy users + tokens (inside the pod)

```sh
POD=$(kubectl -n ntfy get pod -l app.kubernetes.io/name=ntfy -o jsonpath='{.items[0].metadata.name}')
kubectl -n ntfy exec "$POD" -- ntfy user add --role=admin admin
kubectl -n ntfy exec "$POD" -- ntfy token add admin          # → FLUX_TOKEN (topic flux-alerts)
kubectl -n ntfy exec "$POD" -- ntfy user add vmalert
kubectl -n ntfy exec "$POD" -- ntfy token add vmalert       # → VMA_TOKEN (topics athanor-*)
kubectl -n ntfy exec "$POD" -- ntfy user add vmagent
kubectl -n ntfy exec "$POD" -- ntfy token add vmagent       # → SCRAPE_TOKEN (/metrics)
kubectl -n ntfy exec "$POD" -- ntfy access admin  'flux-alerts'      rw
kubectl -n ntfy exec "$POD" -- ntfy access vmalert 'athanor-*'      rw
kubectl -n ntfy exec "$POD" -- ntfy access vmagent 'athanor-*'      ro
```

Confirm exact subcommand flags with `ntfy user --help` (image `ghcr.io/0xerr0r/ntfy:v0.34.0`).

## 2. Store tokens in Vault, extend ExternalSecrets

- Add properties under `secret/data/k8s/ntfy` (same path the existing
  `ntfy-auth` ExternalSecret already reads): one per token above.
- `flux-system/ntfy-auth` already exists — verify its `auth_header` value matches
  the provisioned FLUX_TOKEN, else update Vault, not the manifest.
- NEW objects (outside the fix track — author them as follow-up work):
  - `victoriametrics` namespace: ExternalSecret exposing VMA_TOKEN for the
    alertmanager webhook (field name TBD against the vmoperator
    `VMAlertmanagerConfig` schema at implementation time — no auth golden exists
    in-repo for `webhook_configs.http_config`, do not invent it now).
  - `ntfy` namespace: ExternalSecret exposing SCRAPE_TOKEN, then set
    `bearerTokenSecret: {name: <secret>, key: token}` on the scrape endpoint,
    following golden `apps/forgejo/base/observability/scrape-service.yaml:19-21`.

## 3. Blackbox probe decision (live evidence required)

`http_2xx` module carries no auth and no in-repo authed-probe golden exists.
After steps 1–2, check what anonymous `GET /` returns under
`require-login: true` (login page 200 → probe stays green, nothing to do;
401/403 → decide): either a dedicated authed blackbox module (blackbox chart
change — coordinate, not this track) or an auth-exempt path. Do NOT relax
`auth-default-access` without an explicit user decision.

## 4. S3 attachments reactivation (server.yaml, currently commented out)

1. Add Vault S3 keys + `ntfy` ExternalSecret entries; export as env from the
   HelmRelease; reference via `$VAR` expansion in `attachment-cache-dir`.
2. FIRST add pod-level label `athanor.io/requires-s3: "true"` to ntfy pods —
   the CCNP egress contract requires it alongside the namespace `s3-client`
   label (see `cnp.yaml` egress comment). Bucket stays `athanor-vault` (ADR-047).
3. Uncomment the S3 block, reconcile, publish a test attachment.

## 5. End-to-end proof (closes the track)

Flux test alert → `flux-alerts` topic; vmalert test → `athanor-system` topic;
`NtfyDown` / `NtfyProbeFailed` silent for >10m.
