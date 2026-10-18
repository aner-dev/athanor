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
| `aner` | admin | all topics (phone subscriber + CLI operations) |
| `alerting` | user | `rw` on `athanor-critical`, `athanor-system`, `athanor-services`, `athanor-flux` |
| anonymous | — | no permissions |

Provisioning is **declarative**: users, ACLs and tokens arrive through the
upstream `NTFY_AUTH_USERS` / `NTFY_AUTH_ACCESS` / `NTFY_AUTH_TOKENS` startup
sync, injected as env from the SOPS-encrypted `ntfy-server-auth` Secret
(`helm-release.yaml:104-119`). Removals delete on restart. `server.yaml` ships
as the plaintext `ntfy-config` ConfigMap and carries **zero** secret material.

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

### Current deviation (debt, not the standard)

`feat/ntfy` shipped a single `alerting` user shared by **both** producers
(Flux `notification-controller` and `vmalertmanager`), and the phone reads as
`aner` (admin). This violates rules 5–6. It is recorded here rather than
silently redefined: the target is per-producer users; splitting users is a
later change that does not touch topics, receivers, or the CNP lanes. Live
state verified 2026-10-18 with `ntfy user list` / `ntfy access`.

## 3. Credentials

Every credential on this path is a Flux-native SOPS/Age Secret (ADR-029,
ADR-071 Option A). No ESO object remains on the alerting path; SOPS for
`apps/observability/ntfy/**` is the placement exception to the app-secret
ExternalSecret norm (ADR-078).

| Secret | Namespace | Shape | Consumer |
| :--- | :--- | :--- | :--- |
| `ntfy-auth` | `flux-system` | `headers: Authorization: Bearer <access-token>` | Flux Provider `secretRef` (`flux-ntfy-alerts.yaml:9-10`) |
| `ntfy-webhook-auth` | `victoriametrics` | `token` (bearer) | Receiver `http_config.bearer_token_secret` (`alerts-manager-ntfy.yaml:37-39`) |
| `ntfy-server-auth` | `ntfy` | `NTFY_AUTH_USERS` / `_ACCESS` / `_TOKENS` + `metrics-bearer-token` | HelmRelease env (`helm-release.yaml:104-119`) and the metrics scrape |

## 4. Rotation runbook

A rotated token is re-encrypted with `sops` and reconciled — never edited in a
live database by hand, and never printed into a terminal, commit message, doc,
or chat.

1. **Issue** a token for the owning user:
   `kubectl -n ntfy exec <pod> -- ntfy token add <user>` (or `ntfy user add`
   first for a new producer). Capture the value into a SOPS edit directly; do
   not echo it.
2. **Record** it in the server plane: `sops set` the `NTFY_AUTH_TOKENS` entry
   of `apps/observability/ntfy/base/security/ntfy-server-auth.yaml`
   (`sops set` / `--value-stdin`; the plaintext never reaches stdout).
3. **Update the consumer** Secret that carries the same token:
   `ntfy-auth` (`flux-system`) or `ntfy-webhook-auth` (`victoriametrics`).
4. **Reconcile** the layers (`05-applications` then `02-controllers-core` /
   `03-controllers-extended`) and prove delivery with a forced alert.
5. **Rotate the phone credential** out-of-band; the native app stores
   user/token, so a stale device token stops receiving until updated.
6. Confirm no plaintext token leaked: the repo secret scan stays clean and a
   scan for the ntfy token marker returns 0 hits outside `*.sops.yaml`.

## Checklist

- [ ] I can name the four self-hosted topics and their consumer class.
- [ ] I know why severity lives in the URL and not in the topic name.
- [ ] I know which Secret carries each producer's credential.
- [ ] I can rotate a token without printing it.
- [ ] I know the per-producer-user standard and its current deviation.
