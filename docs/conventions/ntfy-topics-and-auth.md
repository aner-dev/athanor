# ntfy topics and auth — convention

Normative rules for every **self-hosted** `ntfy` topic and credential on the
`athanor` cluster. It answers: how a topic is named, who may publish or read
it, how tokens are provisioned, and how a token is rotated. The external
`ntfy.sh` watcher plane is owned by
[watcher-scripts](watcher-scripts.md), not by this file.
For the pipeline itself see [Alerts pipeline](../guides/alerts-pipeline.md);
for the workload see
[ntfy README](../../apps/observability/ntfy/base/README.md).

## 1. Topic naming

1. **Prefix.** Every self-hosted topic is prefixed `athanor-`, lowercase ASCII
   kebab-case. The external plane uses its own random `homelab-*` names.
2. **One topic per consumer class**, never one per alert, per receiver, or per
   producer instance.
   - `athanor-critical` — severity `critical` (phone-worthy in seconds).
   - `athanor-system` — infrastructure / security / networking / storage.
   - `athanor-services` — apps.
   - `athanor-flux` — Flux GitOps reconciliation events.
   The authoritative producer→topic map lives in
   [observability-stack](../guides/observability-stack.md) and the registry
   table in the [ntfy README](../../apps/observability/ntfy/base/README.md).
3. **Severity is a message property, never part of the name.** Priority and
   tags ride in the receiver URL query (`?priority=…&tags=…&title=…`,
   `alerts-manager-ntfy.yaml:32,43,52`), not in the topic.
4. **Topic lifecycle.** ntfy has no separate "create topic" step: under
   `auth-default-access: "deny-all"` (`server.yaml:26`) a topic exists once an
   ACL entry and a first publish exist. Deleting a topic means deleting its ACL
   entry **and** updating the registry tables above.

## 2. Auth model

The broker is closed by construction: `deny-all` (`server.yaml:26`),
`require-login: true` (`:35`), `enable-signup: false` (`:33`). There is no
anonymous window and none is hardcoded.

| Actor | Role | ACL |
| :--- | :--- | :--- |
| `aner` | admin | all topics (CLI and phone administration only) |
| `flux-producer` | user | `wo` on `athanor-flux` |
| `vma-producer` | user | `wo` on `athanor-critical`, `athanor-system`, `athanor-services` |
| `phone` | user | `ro` on all four topics |
| `agent-reader` | user | `ro` on all four topics (attended agent sessions, report-only) |
| anonymous | — | no permissions |

The command lane's pair — `phone-cmd` (`wo`) and `zeroclaw-sub` (`ro`) on
`athanor-commands` — is an alert-free lane documented in the command-intake
table of `docs/guides/observability-stack.md`; it is not a routing actor and is
deliberately absent from this table.

Provisioning is **declarative**: users, ACLs and the **producer** tokens
arrive through the upstream `NTFY_AUTH_USERS` / `NTFY_AUTH_ACCESS` /
`NTFY_AUTH_TOKENS` startup sync, injected as env from the SOPS-encrypted
`ntfy-server-auth` Secret (`helm-release.yaml:104-119`). The sync reconciles
only the entries it provisioned: removing one from the config deletes it on the
next restart, while a CLI-issued token (the `phone` one, §3) is not provisioned
and is left untouched. Upstream "upgrades" a CLI-created user to *provisioned*
the moment it appears in the config (<https://docs.ntfy.sh/config/>), so
`agent-reader` — created with `ntfy user add`, then declared here — is removed
by deleting its config entry, never by `ntfy user remove`, which the next
restart would simply undo. `server.yaml` ships as the plaintext `ntfy-config`
ConfigMap and carries **zero** secret material.

### The standard

5. **One user per producer.** Each producer gets its own ntfy user, ACL
   `wo` (write-only) on exactly the topics it publishes; one access token per
   user; tokens are never shared between producers.
6. **Subscribers get a distinct user** with `ro` on the topics they read. The
   `admin` user exists for CLI operations and phone administration, and is not
   the steady-state producer identity.
7. **No wildcard `wo`** and no `everyone`/`*` entry. Every grant names a topic.
8. Upstream note that drives rule 5: "access tokens grant users **full access
   to the user account**" (<https://docs.ntfy.sh/config/>). The ACL on the
   *user* is the real scope, so a leaked producer token can publish but cannot
   subscribe to the phone's history.

### Deviation history (resolved 2026-10-19)

`feat/ntfy` shipped a single `alerting` user shared by **both** producers
(Flux `notification-controller` and `vmalertmanager`), with the phone reading
as `aner` (admin). That violated rules 5–6 and was recorded as debt instead of
being silently redefined.

The deviation is **closed**: the leaked shared bearer was rotated, the
`alerting` identity was deleted, and the declared model is now one `wo` user
per producer plus a distinct `ro` subscriber (`flux-producer`, `vma-producer`,
`phone`, `agent-reader`; admin remains `aner`). No producer or subscriber uses
the admin identity. Change owned by T10.0 of `odd/tasks/fix-alerts-pipeline.md`.

## 3. Credentials

Every credential on this path is a Flux-native SOPS/Age Secret (ADR-029,
ADR-071 Option A). No ESO object remains on the alerting path; SOPS for
`apps/observability/ntfy/**` is the placement exception to the app-secret
ExternalSecret norm (ADR-078).

| Secret | Namespace | Shape | Consumer |
| :--- | :--- | :--- | :--- |
| `ntfy-auth` | `flux-system` | `headers: Authorization: Bearer <access-token>` | Flux Provider `secretRef` (`flux-ntfy-alerts.yaml:9-10`); token belongs to `flux-producer` |
| `ntfy-webhook-auth` | `victoriametrics` | `token` (bearer) | Receiver `http_config.bearer_token_secret` (`alerts-manager-ntfy.yaml:37-39`); token belongs to `vma-producer` |
| `ntfy-server-auth` | `ntfy` | `NTFY_AUTH_USERS` / `_ACCESS` / `_TOKENS` | HelmRelease env (`helm-release.yaml:104-119`) |

The `phone` token is **not** stored in Git: subscriber credentials are issued
out-of-band with `ntfy token add phone` (a non-provisioned token) and entered
into the native app.

**Restart and loss behaviour.** The startup sync reconciles only *provisioned*
tokens — upstream's `user.Manager.maybeProvisionUsersAccessAndTokens` →
`maybeProvisionTokens` enumerates provisioned tokens only — so the CLI-issued
`phone` token is **not** deleted on a pod restart; it lives in `user.db` on the
`ntfy-data-pvc`. It *is* destroyed when the `phone` user is removed from
`NTFY_AUTH_USERS` (removing a provisioned user deletes its tokens), when the
auth DB/PVC is lost or recreated, or when the token is rotated (see §5).
Re-issue it with `ntfy token add phone` and re-enter it in the app after any of
those events. The server `/metrics` endpoint is anonymous by design (verified
live 2026-10-19: anonymous `200`, unknown Bearer `401`), so no metrics
credential exists.

## 4. Adding a topic (runbook)

1. **Name it** per rules 1–3: `athanor-<consumer-class>`, lowercase kebab-case,
   severity as a message property. One topic per consumer class, never per
   alert or per producer instance.
2. **Grant the ACL** in `NTFY_AUTH_ACCESS` inside the SOPS
   `ntfy-server-auth` Secret: one `wo` entry for the producer user and one
   `ro` entry for each subscriber (`phone`, the device, and `agent-reader`, the
   attended read lane). No wildcard, no `rw`. Write it with
   `sops set --value-stdin`, never by editing the decrypted file. The reader's
   token does not go into `NTFY_AUTH_TOKENS`: it is CLI-issued and host-plane
   seated, exactly like the phone's.
3. **Point the producer at it**: Flux `Provider.spec.address`
   (`…/provider-api/flux-ntfy-alerts.yaml`) or the VMAlertmanager receiver
   `webhook_configs[].url` (`…/alerts/alerts-manager-ntfy.yaml`).
4. **Update both registry tables**: the routing table in
   `docs/guides/observability-stack.md` **and** the producer→topic table in
   `apps/observability/ntfy/base/README.md`. A topic is not real until both
   rows exist.
5. **Subscribe the phone** with the `phone` credentials, out-of-band. The
   device token is never committed; it is CLI-issued (non-provisioned) and
   therefore survives restarts — see §3 for the re-issue triggers.
6. **Prove it** with a forced alert: exactly one message on the new topic, and
   `hubble observe --verdict DROPPED` shows no drop on the producer→ntfy edge.
   The Hubble relay is currently unavailable (open dependency, Finding 3 in
   `odd/tasks/fix-alerts-pipeline.md`), so record the drop check as pending
   until it is restored.
7. **Reconcile** `05-apps` (server ACL) first, then the producer layer
   (`02-controllers-core` for Flux, `03-controllers-extended` for VM), and
   record the evidence.

## 5. Rotation runbook

A rotated token is re-encrypted with `sops` and reconciled — never edited in a
live database by hand, and never printed into a terminal, commit message, doc,
or chat.

1. **Issue** a token for the owning user:
   `kubectl -n ntfy exec <pod> -- ntfy token add <user>` (or `ntfy user add`
   first for a new producer). Capture the value into a SOPS edit directly; do
   not echo it. The value must be a 32-character `tk_…` string.
2. **Record** it in the server plane: `sops set` the `NTFY_AUTH_TOKENS` entry
   of `apps/observability/ntfy/base/security/ntfy-server-auth.yaml`
   (`sops set` / `--value-stdin`; the plaintext never reaches stdout).
3. **Update the consumer** Secret that carries the same token:
   `ntfy-auth` (`flux-system`, `flux-producer`) or `ntfy-webhook-auth`
   (`victoriametrics`, `vma-producer`).
4. **Reconcile** the layers (`05-apps` then `02-controllers-core` /
   `03-controllers-extended`) and prove delivery with a forced alert.
5. **Rotate the phone credential** out-of-band; the native app stores
   user/token, so a stale device token stops receiving until updated. The
   `phone` user is `ro` on the four topics; issue its token with
   `ntfy token add phone` and never commit it.
6. Confirm no plaintext token leaked: the repo secret scan stays clean and
   `rg -n 'tk_[A-Za-z0-9_-]{29}' --glob '!*.sops.yaml' .` returns 0 hits (the
   full 32-character token form, so the short `tk_…` placeholder does not
   match).

## Checklist

- [ ] I can name the four self-hosted topics and their consumer class.
- [ ] I know why severity lives in the URL and not in the topic name.
- [ ] I know which Secret carries each producer's credential.
- [ ] I can rotate a token without printing it.
- [ ] I know the per-producer-user standard and that the shared-user deviation is closed.
- [ ] I can add a topic end to end: ACL → producer → both registry tables → phone → proof.
