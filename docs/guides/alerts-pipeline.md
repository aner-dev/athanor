# Cluster alerts pipeline — producers, transport, and the why

The `athanor` incident-response path: two independent producer lanes converge
on one self-hosted `ntfy` sink, and that sink has two consumers — the
maintainer's phone and, since 2026-11-13, an attended read-only agent lane that
reads the four alert topics and proposes next actions but never acts
([agent ntfy reader](agent-ntfy-reader.md)).
This guide records **why** the pipeline is shaped this way, with `file:line` or
live evidence per claim. Topic and credential rules live in
[ntfy topics and auth](../conventions/ntfy-topics-and-auth.md); the workload
detail lives in the
[ntfy README](../../apps/observability/ntfy/base/README.md); the metrics-side
routing table lives in [observability-stack](observability-stack.md).

## Topology

```mermaid
flowchart LR
    subgraph producers[Producers]
        NC[Flux notification-controller<br/>flux-system]
        VMA[vmalertmanager<br/>victoriametrics]
    end
    SINK[ntfy :8080<br/>deny-all + require-login]
    PHONE[phone · native ntfy app]
    AGENT[agent-reader · attended CLI<br/>report-only]
    WATCH[workstation cron watchers]
    EXTERNAL[external ntfy.sh topic]

    NC -->|generic Provider, Bearer header| SINK
    VMA -->|3 webhook receivers, Bearer| SINK
    SINK --> PHONE
    SINK -->|poll, report-only| AGENT
    WATCH --> EXTERNAL
```

## Why one sink and two lanes

`ntfy` is the single sink because it is already the broker the phone
subscribes to and it accepts plain HTTP POSTs from unrelated producers — no
per-producer agent. The two lanes stay **independent by design**: a Flux alert
about a failed reconcile must not depend on the metrics stack, and a
VictoriaMetrics alert about the cluster must not depend on GitOps. Keeping
them separate is ADR-029's circular-dependency argument applied one level up.

## Why the Flux lane does NOT go through VMAlertmanager

Routing Flux events through VMAlertmanager (via an adapter or a
`Provider.type: alertmanager` matcher) would make the GitOps lane fail whenever
VMAlertmanager is down — exactly the failure an outage alert must survive.
Instead the Flux Provider POSTs straight at ntfy
(`infrastructure/controllers/core/system/flux-operator/base/observability/provider-api/flux-ntfy-alerts.yaml:8`).
VMA stays the hub for **metric** alerts only; its routing table is not
redesigned here (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:6-27`).

## Why no adapter or bridge

Flux v2.9.1 has no native `ntfy` provider type, but its `generic` Provider
already POSTs the event payload at any URL and supports a `headers` dictionary
from the referenced Secret. ntfy accepts a generic JSON body as the message
text, and formatting already lives in the receiver URL query parameters
(`alerts-manager-ntfy.yaml:32,43,52`) plus the error Alert. A
`src/flux2alertmanager/` bridge was rejected: it adds a component on the
incident path for zero gain (ADR-029 simplicity driver). Nothing was built
under `src/`; the gitOps lane is `flux-ntfy-alerts.yaml` rewritten in place.

## Why `generic` + `headers` instead of a new provider type

There is no native `ntfy` Provider in Flux v2.9.1
(<https://fluxcd.io/flux/components/notification/providers/>). The `generic`
Provider's referenced Secret may carry `address`, `proxy`, `token`,
`username`, `headers`; `headers` is a string-to-string map added to the POST.
So `headers: "Authorization: Bearer <token>"` is the supported mechanism
(consumed at `flux-ntfy-alerts.yaml:9-10`).

## Why SOPS and not ESO on this path

ADR-029 (**Accepted**) mandates Flux-native SOPS/Age for the core alerting
path and explicitly rejects ESO + OpenBao for `VMAlertmanager` and the Flux
Notification Controller: if OpenBao or ESO is down, the secret engine failure
must not silence the alert about that very failure. Secrets are static
low-churn tokens, so SOPS costs nothing operationally. ADR-071 (Option A)
re-affirmed this and migrated the pipeline. SOPS under
`apps/observability/ntfy/**` is the placement exception to the app-secret
ExternalSecret norm (ADR-078). Zero ESO objects remain on this path.

## Why the routing table looks like this, and why severity is in the URL

`alerts-manager-ntfy.yaml:6-27` routes by label, not by topic. The
authoritative receiver→topic table (including the Flux row) lives in
[observability-stack](observability-stack.md#alert-routing-phone-worthy-in-seconds)
— single source of truth per the [ntfy README](../../apps/observability/ntfy/base/README.md).
In short: `severity = critical` → `athanor-critical`, the
infrastructure/security/networking/storage alert groups → `athanor-system`,
apps → `athanor-services`, and Flux errors → `athanor-flux`.

Grouping is `alertname, namespace, job` with `group_wait: 30s`,
`group_interval: 5m`, `repeat_interval: 12h` — page once, then silence.
Priority, tags and title are **message properties** in the receiver URL query
(`:32,43,52`), never part of the topic name: the topic answers "who reads
this", the query answers "how urgent is it".

The Flux lane uses one topic, `athanor-flux`. It carries only errors: the
former `flux-info-alerts` was deleted because `eventSeverity: info` forwards
errors too, so two Alerts on the same provider delivered every error twice, and
Flux offers no non-brittle "info but not error" filter. The reason is recorded
in `flux-ntfy-alerts.yaml:34-40`.

## CNP lane map (both sides must be open)

The `ccnp-global-zero-trust-baseline` enables egress enforcement everywhere, so
each producer→ntfy edge needs **producer egress and ntfy ingress**:

| Edge | Producer egress | ntfy ingress |
| :--- | :--- | :--- |
| Flux → ntfy | `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml:83-91` | `apps/observability/ntfy/base/networking/cnp.yaml:33-40` (peer `io.cilium.k8s.policy.serviceaccount=notification-controller`, ns `flux-system`; ADR-086) |
| vmalertmanager → ntfy | `infrastructure/controllers/extended/observability/victoriametrics/base/networking/cnp.yaml:70-88` | `apps/observability/ntfy/base/networking/cnp.yaml:72-79` (peer `app.kubernetes.io/name=vmalertmanager`, ns `victoriametrics`) |

Namespace pins are **mandatory**: a bare `matchLabels` set resolves against the
policy's own namespace, not the peer's (`cnp.yaml:65-71`). The Gateway/Envoy
peer (`:43-50`) is the browser path, not a producer.

## The absence model (ADR-092)

An alert that watches a target expresses three states, not two:

```promql
up{job="X"} == 0 or absent(up{job="X"})
```

`up` is a series produced by the scrape itself. If the scrape stops, the
series stops with it, and a comparison against a series that no longer exists
evaluates to nothing - the rule never becomes active, and the absence of an
alert looks exactly like the absence of a problem. That is how the plane
stayed green for ten days while it was down.

| Layer | Question | Detected by |
| :--- | :--- | :--- |
| target | is the target alive? | `up{job="X"} == 0` |
| job | does the target still exist in the plane? | `absent(up{job="X"})` |
| pipeline | is the plane itself alive? | the watchdog (below) |

The absent arm keeps the job's identity: a rule carrying an
`absent(up{job="X"})` arm MUST carry a static `labels: {job: "X"}`, or the
absent branch fires with no job and a receiver that routes by job cannot tell
which target went missing. The contract is mechanical and enforced by
`scripts/check-vmrules.sh` (C1 absence arm, C2 static job label, C3
alertgroup, C4 unique names, C5 inventory coverage). Ojo con el alcance de C3: el
`alertgroup` declarado en `spec.groups[].labels` llega a la alerta como
`exported_alertgroup` (vmalert es dueño de la key `alertgroup`) y por lo tanto
**no rutea** — la alerta cae en el receiver `blackhole`. La forma que rutea es
`severity: critical` o el label `namespace` por-alerta; medido 2026-11-11 y
re-medido 2026-11-13 durante la prueba de entrega.; the scrape inventory
(`tests/observability/expected-targets.yaml`) is the SSOT for what MUST be
scraped.

Selection is explicit too (B6): the VMAlert engine runs with
`selectAllByDefault: false` and loads only rules labelled
`athanor.io/rule: "true"`; the VMAlertmanager merges only the
VMAlertmanagerConfigs labelled `athanor.io/config: "true"`. A rule that is
not labelled is not evaluated - and a rule that IS evaluated was chosen on
purpose.

## The watchdog - the dead-man switch

One rule fires unconditionally (`vector(1)`): `VictoriaMetricsHeartbeat`
(`infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/heartbeat-watchdog-rule.yaml`).
It is not an alert about anything - it is the assertion that the pipeline
itself is working. Its **absence** is the signal.

It has its own route and its own receiver (`heartbeat-sink`, matched by the
`watchdog: "true"` label, 24h repeat), because a receiver that fires
constantly is a receiver people mute, and a muted receiver cannot be a
witness. The in-cluster half is the rule; the **witness** is out of cluster:

```bash
scripts/check-vm-heartbeat.sh --cron   # host cron, pushes to an EXTERNAL topic
```

The witness reads two independent facts through the Kubernetes API - the
watchdog rule is firing and was evaluated recently (rule engine + datasource
alive), and the dispatcher holds it as an active alert (dispatch path alive) -
and pushes a transition to an external topic (`NTFY_URL`), never to the
in-cluster ntfy. A watcher of cluster health must not report through the
thing it watches ([watcher-scripts](../conventions/watcher-scripts.md)).

Residual risk, stated plainly: the witness lives on the host, outside Flux
and outside every guarantee this repo makes. That is the point - a witness
inside the blast radius is not a witness - but it does mean the switch has a
host-shaped dependency (the host's cron, its kubeconfig and its network to
the external topic). The internal heartbeat topic (`athanor-heartbeat`) is
NOT provisioned yet: a new ntfy topic needs an ACL entry in the
SOPS-encrypted `ntfy-server-auth` Secret, so the heartbeat posts to the
system topic under its own title until that secret edit lands.



| Failure | Effect on the in-cluster lane | Why |
| :--- | :--- | :--- |
| VMAlertmanager down | metric alerts stop | it is the metrics-lane hub; Flux alerts unaffected (independent lane) |
| OpenBao / ESO down | none | the alerting path uses SOPS Secrets already in etcd (ADR-029) |
| ntfy down | both in-cluster lanes stop | single sink; the external watcher plane is unaffected |
| cluster/gateway down | in-cluster lane silent | workstation watchers push to the external `ntfy.sh` topic instead |

The external watcher plane is the fallback for cluster death or gateway outage
and **must not cross** the in-cluster plane
([watcher-scripts](../conventions/watcher-scripts.md), "Alert-path
independence"; registry in the [ntfy README](../../apps/observability/ntfy/base/README.md)).

## Verification and troubleshooting order

1. **Reachability:** `up{job="ntfy"}==1` and `probe_success{job="blackbox-ntfy"}==1`.
2. **Auth:** anonymous POST to `:8080/<topic>` returns 403 (proven live
   2026-10-18 from the vmalertmanager pod); a producer POST returns 200. A 401
   means a missing/rotated token, not a network problem.
3. **Cilium:** `hubble observe --verdict DROPPED` filtered on `ntfy`; any drop
   on a producer→ntfy edge is a missing side of the pair above.
4. **Delivery:** force one alert per topic (`amtool` / a temporary `VMRule`,
   or a reconcile failure for Flux) and expect exactly one message per topic.
5. **Layers:** `scripts/validate-yaml.sh` (L1 signal),
   `scripts/validate-kustomize.sh` (L2 gate), `scripts/validate-kubeconform.sh`
   (L3 gate), `flux diff` (L6) — see [testing and validation](testing-and-validation.md).

**Troubleshooting order:** reachability → auth (401/403) → CNP (dropped flows)
→ delivery (forced alert) → validation. Do not relax `auth-default-access` or
widen a CNP peer to make a probe pass.
