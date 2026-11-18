# ntfy — internal notification broker

`apps/observability/ntfy/` deploys the self-hosted [ntfy](https://ntfy.sh)
server that carries in-cluster notifications (Flux reconciliation events and
VictoriaMetrics alerts) to the owner's phone, plus the docs for the external
ntfy.sh watcher plane that survives cluster loss.

Every claim below carries `file:line` or a live probe. A section that cannot
answer its question does not belong here.

Owner: `aner` (`base/namespace.yaml:18`). Namespace `ntfy`, single-node
homelab cluster; no HA posture by design.

## Topology: 2 planes, 2 producers, 1 sink

| Plane | Sink | Failure domain it covers |
| :--- | :--- | :--- |
| In-cluster | `ntfy.ntfy.svc.cluster.local:8080` (this app) | Anything alive while the cluster is up |
| External watcher | ntfy.sh topic URL (runtime config, never in repo) | Cluster death, gateway outage, home-internet loss |

The two planes do **not** cross: a watcher of cluster health must not push
through the cluster it watches (`docs/conventions/watcher-scripts.md`,
"Alert-path independence"). Consolidating them would silence exactly the
watcher that reports cluster death.

| Producer | Transport | Endpoint | Topic |
| :--- | :--- | :--- | :--- |
| Flux `notification-controller` | Kubernetes `Provider` (generic) | `flux-ntfy-alerts.yaml:8` — ClusterIP svc | `athanor-flux` |
| `vmalertmanager` | 3 webhook receivers | `alerts-manager-ntfy.yaml:30-56` — ClusterIP svc | `athanor-critical`, `athanor-system`, `athanor-services` |
| Workstation cron watchers | `scripts/check-*.sh --cron` | `$NTFY_URL` at runtime | external ntfy.sh topic |

`base/networking/route-http.yaml:11` exposes `ntfy.athanor.local` through the
internal Cilium Gateway only (`internal-gateway`, `sectionName: websecure`);
`base/server.yaml:2` pins `base-url` to the same single hostname. There is no
external reverse proxy and no TLS-passthrough, so a second hostname would be
dead configuration. Internal DNS follows `docs/conventions/dns-subdomains.md`.

## Auth plane: SOPS, no ESO, no anonymous posts

The server is closed by construction: `auth-default-access: "deny-all"`
(`base/server.yaml:26`), `require-login: true` (`:35`), `enable-signup: false`
(`:33`). Anonymous reads and writes are rejected; there is no anonymous
window, and none is hardcoded.

Three SOPS-encrypted Secrets carry the credentials (ADR-029 for the alerting
plane, ADR-071 Option A for this pipeline):

| Secret | Namespace | Shape | Consumer |
| :--- | :--- | :--- | :--- |
| `ntfy-auth` | `flux-system` | `headers: Authorization: Bearer <access-token>` | Flux Provider `secretRef` (`flux-ntfy-alerts.yaml:9-10`), token of `flux-producer` |
| `ntfy-webhook-auth` | `victoriametrics` | `token` (bearer) | Receiver `http_config.bearer_token_secret` (`alerts-manager-ntfy.yaml:37`), token of `vma-producer` |
| `ntfy-server-auth` | `ntfy` | `NTFY_AUTH_USERS` / `_ACCESS` / `_TOKENS` | HelmRelease env (`helm-release.yaml:104-119`) |

Identities (declared in `NTFY_AUTH_*`, authoritative table in
[the convention](../../../../docs/conventions/ntfy-topics-and-auth.md)):
`flux-producer` (`wo` on `athanor-flux`), `vma-producer` (`wo` on the three
metric topics), `phone` (`ro` on all four), `aner` (admin, CLI only). The phone
token is issued out-of-band and never stored in Git.

Users, ACLs and the **producer** tokens are provisioned **declaratively**
through upstream's `NTFY_AUTH_*` startup sync (env, comma-separated) — not a
CLI init Job and not `base/server.yaml`, which ships as the plaintext
`ntfy-config` ConfigMap. The sync reconciles only what it provisioned:
declarative entries removed from the config are deleted on restart, while the
CLI-issued `phone` token is not provisioned and is left untouched (it lives in
`user.db` on the PVC). It is destroyed when the `phone` user is removed
from `NTFY_AUTH_USERS`, when the auth DB/PVC is lost, or on rotation; re-issue
it with `ntfy token add phone` and re-enter it in the app after any of those
events.

**Phone transport: WebSockets.** Phone subscriptions should use the app's
WebSocket mode (`<topic>/ws`, accept the in-app "switch to WebSockets"
recommendation). WS is an HTTP Upgrade on the same listener — no server knob
(`server.yaml` needs nothing) and no pipeline change; any dumb TCP forward in
front (adb reverse, port-forwards) carries it untouched. Matters for the
F-Droid build, which runs instant delivery (foreground service, no FCM) and
burns less battery on WS than on a long-lived SSE stream.

**Why SOPS and not ExternalSecrets:** the alerting plane was frozen on this
question until ADR-071 was accepted with Option A, which re-affirms ADR-029,
migrates this pipeline to SOPS and lifts the freeze. `external-secret-ntfy.yaml`
was deleted and the orphan `bao-seed-all` ntfy stanza removed. Zero ESO objects
remain on this path. SOPS auth provisioning for `apps/observability/ntfy/**` is
the **placement exception** to the app-secret ExternalSecret norm (ADR-078):
ntfy's auth material is app-shaped and lives with the workload; `infrastructure/`
SOPS needs no exception because it is bootstrap-plane (ADR-032).

Never print these values. Rotation is a SOPS edit plus a reconcile; the phone
credential is delivered out-of-band.

## Storage strategy: SQLite on PVC, attachments off

ntfy runs **three** stores, and only one of them is covered by S3:

| Store | Path | Content | Persistence |
| :--- | :--- | :--- | :--- |
| Message cache | `/var/cache/ntfy/cache.db` (`server.yaml:18`) | Last 12h of messages (`:21`) | PVC |
| Auth DB | `/var/lib/ntfy/user.db` (`server.yaml:25`) | Users, ACLs, tokens | PVC (reconstructible from SOPS except the out-of-band `phone` token, which is re-issued) |
| Attachment blobs | `attachment-cache-dir` | **Disabled** (`server.yaml:69-83`) | n/a |

Both live on one dedicated 2Gi `local-path-retain` PVC named
`ntfy-data-pvc` (`storage/pvc.yaml:9`, referenced by
`helm-release.yaml:154` via `existingClaim` — single chart mechanism, mounted
at both `/var/lib/ntfy` and `/var/cache/ntfy`).

**Why not S3:** `attachment-cache-dir` covers only blobs — it backs up neither
`user.db` nor `cache.db`. "S3 backup" would be a category error; single-node
RustFS shares the same disk, so it adds organization but zero resilience. The
pipeline is text-only POSTs; no producer issues a file `PUT`.

**Why not PostgreSQL:** `database-url` would replace *all* SQLite stores with a
whole stateful dependency (pool tuning, credentials, HA posture) for databases
that are tiny and already persistent.

The class's limits are irrelevant because growth is bounded by construction:
attachments off, `message-size-limit: "4k"` (`server.yaml:106`), 12h prune.
`local-path-retain` ignores capacity requests and cannot be resized — if size
ever matters, the move is class migration, not resize.

**Reopen trigger:** a real file-`PUT` use case, canonically camera/automation
snapshots (Frigate-style `curl -T snapshot.jpg`), never cluster alerts
(VMAlert/Flux payloads are text by nature). Pre-agreed shape on reopen: local
`attachment-cache-dir` first with explicit limits, S3 only on proven volume
pressure; clips/video go by external URL, which has no size or expiry limit.
The same trigger reopens the parked `frigate+ntfy` integration.

## CNP lanes: pod-to-pod peers

`endpointSelector` is `app.kubernetes.io/name=ntfy`
(`base/networking/cnp.yaml:17-19`) — the taxonomy's enforced-policy primary
workload identifier, kept stable by `nameOverride: ntfy`
(`helm-release.yaml:28`, ADR-085). All gateway traffic arrives on `8080/TCP`.

| Lane | Peer | Why it exists |
| :--- | :--- | :--- |
| 0 (`cnp.yaml:35-36`) | `SA=notification-controller` + `ns=flux-system` | Flux alert delivery. The controller has no `app.kubernetes.io/name`, so ADR-086 Tier 1 uses the Cilium-native ServiceAccount key. Without this lane the alert path was silently dead (Hubble `DROPPED`). |
| 1 (`cnp.yaml:45-46`) | `cilium-envoy` + `ns=kube-system` | Gateway ingress. Singleton platform peer, no category AND (ADR-061). |
| 2 (`cnp.yaml:51-59`) | *deliberately absent* | `ccnp-metrics-target-ingress` already allows `vmagent` and `prometheus-blackbox-exporter` into every metrics target; a local copy would be dead weight, not defense in depth. |
| 3 (`cnp.yaml:74-75`) | `vmalertmanager` + `ns=victoriametrics` | VM alert delivery. |

**Two selector traps are encoded here, both live-proven:**

1. A bare `fromEndpoints` matchLabels set is resolved with the **policy's own
   namespace** (`ntfy`), so the pre-fix lane compiled to
   `app…=vmalertmanager` + `pod.namespace=ntfy` and could never match a
   `victoriametrics` pod. The `k8s:io.kubernetes.pod.namespace` pin is
   mandatory for every cross-namespace peer.
2. The chart-level name is not the pod label: the peer is
   `vmalertmanager`, never `vmalert`. Never select on the chart's naming.

`app.kubernetes.io/component` is metadata-only with violations
(`docs/guides/labels-taxonomy.md:57`) and must not be used as a selector.

**Live check:**

```bash
CIL=$(kubectl -n kube-system get pods -l k8s-app=cilium -o name | head -1)
kubectl -n kube-system exec "$CIL" -c cilium-agent -- \
  cilium-dbg endpoint get 366 -o json | jq '.status.policy.realized.l4.ingress[].rule'
hubble observe --namespace ntfy --verdict DROPPED --last 300
```

## VM alert lane: the egress side lives elsewhere

An ingress lane alone never made the VM path work: egress enforcement on the
`vmalertmanager` pod is owned by
`infrastructure/.../victoriametrics/base/networking/cnp.yaml`
(`cnp-victoriametrics-pipeline`), whose lane 3 admits
`app.kubernetes.io/name=ntfy` + `ns=ntfy` on `8080/TCP`. The same namespace-pin
rule applies there. A change to ntfy's peers that does not add the matching
egress lane changes nothing on the wire.

## Flux lane: direct POST, no bridge

The Flux Provider POSTs an event payload straight at the ntfy publish endpoint
(`flux-ntfy-alerts.yaml:8`). ntfy natively accepts a generic JSON body as the
message text, and formatting already lives in the receiver URLs plus the
error/info `Alert` split (`:16`, `:38`), so a formatting bridge was rejected: it
would add a component on the incident path for no gain (ADR-029 simplicity
driver).

**Proxy trap — never point a producer at the Gateway route.** Both producers
address the ClusterIP service (`ntfy.ntfy.svc.cluster.local:8080`), never
`https://ntfy.athanor.local`. No identity-aware proxy fronts ntfy today; if
Authelia (or any SSO proxy) ever does, the Gateway route **must** bypass it —
the native phone app completes only user/token/basic auth and would die
silently behind a login flow. Keep both producers on the ClusterIP service
regardless of what fronts the route.

## Phone matrix

Transport is the headscale tailnet, so `ntfy.athanor.local` stays an internal
name with no public path (Tailscale's own app is L3 only and renders nothing —
the native ntfy app is mandatory). Credentials reach the device out-of-band,
strictly after the server users exist; **no phone number or MSISDN ever appears
anywhere** — ntfy authenticates app subscriptions with user/token, not a
number.

| Platform | Client | Why |
| :--- | :--- | :--- |
| Android | ntfy from F-Droid | No Firebase dependency and instant delivery always-on; the Play flavor adds a Google dependency for zero benefit because self-hosted ntfy never uses FCM (no `firebase-key-file` on this server). |
| iPhone | ntfy from the App Store | Only option — no self-hosted alternative exists. |

Setup: subscribe all **5** topics (4 self-hosted + the ntfy.sh watcher topic)
with the `phone` credentials (issued out-of-band); configure ≥4 Android
notification channels, with priority-5 urgent alerts mapped to DND-override.
Proof of the instant path is a forced alert received with the **screen off**
(doze), not a foreground test.

**Status: PENDING (human step).** Device registration, tailnet reachability and
the doze proof require the owner's phone.

## Cron × ntfy

Watchers follow `docs/conventions/watcher-scripts.md`: report-only, `--cron`
quiet mode, a state file for transitions, and a **mandatory push endpoint** —
`NTFY_URL` is required in `--cron` mode and the script exits `2` without it.
Topic URLs are runtime config (crontab environment) and never repo content: a
topic URL with auth is a capability. Scheduled runs go to the external ntfy.sh
plane, never to the in-cluster sink.

## Topics and owners

| Topic | Plane | Producer | Producer identity |
| :--- | :--- | :--- | :--- |
| `athanor-flux` | in-cluster | Flux notification-controller | `flux-producer` |
| `athanor-critical` | in-cluster | vmalertmanager (severity=critical) | `vma-producer` |
| `athanor-system` | in-cluster | vmalertmanager (infra/security/networking/storage) | `vma-producer` |
| `athanor-services` | in-cluster | vmalertmanager (apps) | `vma-producer` |
| `athanor-commands` | in-cluster (+tailnet serve pending, T5) | phone (ntfy app) | `phone-cmd` |
| ntfy.sh watcher topic | external | workstation cron watchers | runtime config (`aner`) |

Subscriber: `phone` (`ro` on the four alert topics) + `zeroclaw-sub` (`ro`
on `athanor-commands`, host-side). `agent-reader` is the attended agent lane:
`ro` on the four alert topics, token in the host-plane record
`secret/data/host/agent/ntfy-reader`, never shared with `phone` (recipe:
`docs/guides/agent-ntfy-reader.md`). Admin `aner` is CLI-only.

Routing table source of truth: `docs/guides/observability-stack.md` (not
redesigned here). Receiver definitions: `alerts-manager-ntfy.yaml:29-56`.

Known limitation carried by the operator, not by this app: the generated
Alertmanager route wraps every `VMAlertmanagerConfig` in a
`namespace="victoriametrics"` matcher, so only alerts labelled with that
namespace reach these receivers — everything else falls to the `blackhole`
default receiver.

## Verification (recorded per release)

```bash
scripts/validate-kustomize.sh apps/observability/ntfy apps   # L2 render
scripts/validate-kubeconform.sh apps/observability/ntfy      # L3 schema
kubectl apply --dry-run=server -f <rendered CNP>             # L4 server
```

- L2: PASS 43/43. L1: only pre-existing findings (long line in `cnp.yaml:16`,
  indentation in the SOPS envelope) — none introduced here.
- L3: sole failure is the known SOPS-envelope artifact on
  `Secret/ntfy-server-auth` (decrypted render validates clean).
- Live: pod Running, HelmRelease `Ready=True` (revision v4), `/v1/health`
  healthy, scrape `job=ntfy` up, notification-controller dispatches with
  zero post-fix failures, and `athanor-flux` holds delivered messages.
- Blackbox probe (T10.4, 2026-10-19): the probe was `probe_success 0` because
  the pod lacked `athanor.io/scrape-target`; `blackbox-cnp` egress selects the
  destination pod by that label (ADR-042) while `ccnp-metrics-target-ingress`
  already admits the blackbox pod. The pod template now carries
  `athanor.io/scrape-target: "pod"` (`helm-release.yaml`,
  `defaultPodOptions.labels`). Live-proven with a temporary pod label:
  `probe_success 1` / HTTP 200 for `http://ntfy.ntfy.svc:8080/`; `0` with the
  label removed after identity recalculation. The manifest fix reverts with
  Flux until this branch merges.
- VM alert lane end-to-end: `vmalertmanager` reaches ntfy after the egress
  lane landed; all three topics receive their webhook and a resolved
  notification is delivered (`send_resolved: true`). Note the operator inlines
  `bearer_token_secret` as plaintext `authorization.credentials` in its
  generated config Secret, so that Secret is credential material too.

## Open items

1. **Rotated (2026-10-19, T10.0).** The shared `alerting` bearer disclosed on
   2026-10-18 is rotated in the worktree: the user was deleted, its token
   replaced by `flux-producer` and `vma-producer` tokens, and both SOPS consumer
   Secrets were re-encrypted. Live activation waits for merge and Forgejo
   restore; the stale artifact still recreates `alerting` (Finding 1 in
   `odd/tasks/fix-alerts-pipeline.md`). The phone must switch to the `phone`
   user out-of-band.
2. Phone registration and the doze proof (human step, see above).
3. Image digest pin for the ntfy image (tag-only today,
   `helm-release.yaml:49-50`).
4. `frigate+ntfy` integration: BLOCKED until security cameras exist; reuses
   the storage reopen shape above.
5. Durable activation of the VM lane and the blackbox pod label waits for this
   branch to merge: Flux reconciles `layer-02`/`layer-03`/`layer-05` from `main`
   every 15m, so the hand-applied egress lane, receiver auth and the
   `scrape-target` pod label revert until then.
