# Scrape contract

Normative contract for what the VictoriaMetrics plane is allowed to scrape and
how a scrape is proven to work. Companion to
[ADR-063](../adr/063-scrape-label-selector-standard.md) (the kind lanes) and
[labels-taxonomy.md](../guides/labels-taxonomy.md) (which keys exist, and who
may read them). This document owns the **inner** layers of a scrape; the
taxonomy owns the **outer** ones.

The SSOT for the list of targets is
[`tests/observability/expected-targets.yaml`](../../tests/observability/expected-targets.yaml).
If a job is not in that file, it is not part of the contract. If a job is in
that file and does not exist, the contract is broken.

## 1. The four layers

A scrape binds to a target through four layers. Every layer must hold; a
break in any one of them produces the same symptom - a job that resolves zero
targets - and the symptom alone never tells you which layer broke.

| Layer | Question | Where it lives |
|-------|----------|----------------|
| 1. Workload | Does the workload exist, and is it up? | the Deployment / StatefulSet / DaemonSet |
| 2. Service | Does a Service front it, with the right ports? | the `Service` (or, for a pod-scoped target, the Pod) |
| 3. Selector | Does the scrape object's selector match that Service's labels? | `spec.selector` on the `VM*Scrape` |
| 4. Port name | Does the endpoint's `port` match a **port name** on the matched Service? | `endpoints[].port` on the `VM*Scrape` |

Diagnosis order is fixed: check layer 1, then 2, then 3, then 4. A repair at
layer 4 is worthless if layer 3 is broken, and both are invisible from the
outside.

### Layer 4 binds by NAME, never by number

`endpoints[].port` is a **port name**, matched against the `name` field of the
Service's `spec.ports[]`. A number there does not mean "this port number" - it
means "the port whose *name* is `8080`", which is a different thing and usually
matches nothing.

### The chart's port name wins

When a Service is owned by a Helm chart, the chart's port name is the
contract. **Never rename a chart port to make a scrape fit.** The scrape
adapts to the chart, not the other way round.

This rule exists because the chart's port name is the one thing you cannot
change without a chart fork, and because the port name is the only stable
handle across chart upgrades. A scrape that hardcodes a port *number* breaks
on the next chart bump that reorders the ports.

When the chart owns the Service and the repo owns the scrape, the repair is
always in the scrape: fix `endpoints[].port` (and `spec.selector` if needed) to
the names the chart actually publishes.

**Verify against the cluster, not against the repo.** The repo is not the
source of truth for chart-owned Service ports. Read the live object:

```bash
kubectl -n <ns> get svc <name> -o jsonpath='{.spec.ports[*].name}'
```

## 2. Verdicts

Every binding check answers with exactly one of four verdicts. There is no
fifth "it is probably fine".

| Verdict | Meaning | Counts as |
|---------|---------|-----------|
| `OK` | Every layer holds; the binding was proven against a concrete target. | pass |
| `FAIL` | At least one layer is broken and the repo owns the broken layer. | fail |
| `UNKNOWN` | The binding cannot be decided from the repo alone (chart-owned target, or a target outside the repo). | fail, unless allowlisted |
| `N/A` | The layer does not apply to this kind of scrape (e.g. there is no Service layer for a pod scrape). | not applicable |

`UNKNOWN` is not a softer `OK`. It is an unproven binding, and it fails the
gate unless it is allowlisted. A checker that reports `UNKNOWN` as a pass is
lying about what it proved.

### The UNKNOWN allowlist

An `UNKNOWN` verdict is only acceptable when it is **registered, owned and
dated** in
[`tests/observability/unknown-allowlist.yaml`](../../tests/observability/unknown-allowlist.yaml):

```yaml
- id: <stable slug>
  target: <the scrape object identity>
  reason: <why the repo cannot decide it>
  owner: <who will fix it>
  expires: <YYYY-MM-DD>
```

Rules:

- every entry carries `reason`, `owner` and `expires` - a missing field is a
  FAIL, not a default;
- **an expired entry is a FAIL**, not a warning: the point of an expiry is to
  force the decision;
- an entry that names a chart-owned target uses `chart:<release>` as the
  target's source;
- the allowlist is an allowlist of *unprovable bindings*, not of failures. A
  `FAIL` never belongs here.

## 3. What the checkers can and cannot prove

`scripts/check-scrape-labels.sh` is a **static** check: it reads the repo, it
never touches the cluster. That boundary decides what its verdict means.

It **can** prove:

- that a discovery selector matches at least one object of the right kind;
- that every lane label resolves to exactly its lane (ADR-063);
- that the scrape object's selector and endpoint port names agree with an
  **in-repo** Service definition in the target namespace.

It **cannot** prove:

- that the chart-owned Service actually publishes the port name the scrape
  expects - that is `UNKNOWN`, and it is allowlisted;
- that anything is actually up, scraped, or receiving data - that is a
  behavioural check, and it runs against the live cluster;
- that the Service exists at all when it is created by a chart.

The full mapping of contract to checker to evidence class lives in
[verifier-registry.md](verifier-registry.md).

## 4. The inventory contract

`tests/observability/expected-targets.yaml` is the SSOT. Two views per entry:

- `job` - the effective PromQL job label, i.e. what `up{job="X"}` matches and
  what the alert rules must use;
- `target` - the vmagent `/targets` scrape-object identity, without the
  trailing `/<index>` that vmagent appends to service and pod scrapes.

They are not always one-to-one: the self-monitoring lane emits four job labels
(`vmsingle`, `vmagent`, `vmalert`, `vmalertmanager`) from a single scrape
object.

`required: false` marks a job that is allowed not to exist, and it MUST carry
a reason in `notes`. A required job that is absent is a FAIL - the absence is
the failure, not a technicality. This is the whole point of B5: a target that
disappears must be loud, because a missing series is indistinguishable from a
healthy one in a dashboard.

## 5. Job label integrity

A scrape that resolves targets but drops the `job` label is broken in a way
that looks healthy: `/targets` shows the targets as up, while every rule and
dashboard that matches on `job` silently sees nothing.

The operator sets the `job` label from `jobLabel` (by default
`app.kubernetes.io/name`) and **removes** the source label it read. An
endpoint-level `relabelConfigs` that then reads that source label sees an
empty value, and `action: replace` with an empty value **deletes** the `job`
label it was about to set.

So: when a scrape carries its own `relabelConfigs` that touch `job`, it must
read from the surviving label (`job`) or from a `__meta_kubernetes_*` source,
never from a label the operator already consumed.

## 6. Productores host-plane (textfile)

Estado que vive en el nodo, fuera del cluster, también es fuente de scrape. El
camino aprobado es **textfile collector de node-exporter**, y el motivo es que no
agrega nada: `hostRootFsMount` ya monta `/` en `/host/root`, así que
`--collector.textfile.directory=/host/root/<dir>` da acceso de lectura sin volumen
nuevo, sin capability, sin credencial y sin un proceso más en el nodo. Lo único
que hay que respetar es el uid: node-exporter corre como **65534**, así que el
directorio tiene que ser traversable y el artefacto `0644`.

Cómo se hace (precedente `scripts/cilium-pre-mangle-guard.sh`,
`odd/tasks/host-plane-guard-observability.md`):

- **un solo escritor**: quien ya produce el estado escribe el `.prom` en la misma
  pasada (`record_outcome`), no un segundo cron que lo re-lea;
- **escritura atómica** (`tmp` + `mv`): un archivo a medio escribir rompe el scrape
  entero, no una serie;
- **el artefacto lleva `# HELP` y `# TYPE`**, siempre;
- **tres series como mínimo** para cualquier productor programado: marca de tiempo
  de la última corrida, contador de trabajo acumulado, y un booleano del veredicto
  ("protegido/no protegido", no "ok/no ok" — un `0` tiene que ser una medición).

**Blast radius que hay que conocer.** Un directorio textfile es un *namespace
compartido*: si otro archivo declara el mismo nombre de métrica con un `# HELP`
distinto (o sin `# HELP`), client_golang **rechaza el gather completo**, con el
endpoint respondiendo `200` y todas las series del collector desapareciendo. Por
eso el artefacto va en un subdirectorio propio cuando el directorio no es
exclusivo, y por eso la alerta `absent()` no es opcional: es la única que puede
ver un gather roto, porque con cero series ninguna regla de staleness dispara.

**Runbook de referencia.** `docs/guides/host-plane-guard-operations.md` — install,
verificación por efecto, qué significa cada alerta, rollback y modos de fallo.

**Regla de oro.** Un productor que corre solo y escribe estado que nadie lee es
una dependencia invisible. Si el estado importa, la serie también
(`docs/adr/110-host-level-datapath-state-outside-gitops.md`, enmienda 2026-11-16).

## 7. The probe path (a second contract, with its own four layers)

Section 1 answers "does vmagent find the scrape object". A **probe** adds a second
question that section 1 never asks: *once the probe runs, can blackbox reach the thing
it probes?* The two are independent, and a probe can fail the second while every layer
of the first holds — the job resolves, `up` stays 1, and `probe_success` reads 0
forever. Nothing in a dashboard distinguishes "the relay is down" from "the probe was
never allowed to reach the relay".

The four layers of the probe path, in diagnosis order:

| Layer | Question | Where it lives |
|-------|----------|----------------|
| 1. Egress lane | May `blackbox-exporter` leave its namespace toward the target's namespace and port? | the target workload's CNP (`fromEndpoints` on `io.cilium.k8s.namespace.labels.athanor.io/network-zone: observability`) |
| 2. Ingress lane | May the target namespace accept that traffic? | `ccnp-metrics-target-ingress` matches the **namespace** on `athanor.io/metrics-scrape: "true"` and the **pod** on `athanor.io/scrape-target` — both halves, two different planes |
| 3. Target shape | Is the target a `host:port` the prober can parse? | the VMProbe's `targets` |
| 4. Module | Does the module match the protocol? | `module:` on the VMProbe |

### A probe is proven in both directions or not at all

```bash
# 1. the probe answers
probe_success{job="<job>"} == 1
# 2. it is not a constant
kubectl -n <ns> scale deploy/<app> --replicas=0   # expect probe_success 0 + the down alert firing
kubectl -n <ns> scale deploy/<app> --replicas=1   # expect 1 and the alert resolving
```

One direction proves the rule is loaded. Only both prove the probe discriminates.

### The duration fingerprint: the diagnostic that separates the layers

`probe_duration_seconds` is the first thing to read when `probe_success == 0`:

| Duration | Means |
|----------|-------|
| tens of microseconds (~0.00007) | the connect died **locally**: a target the prober could not parse. No packet left the pod. |
| ~1–4 milliseconds, status 0 | DNS resolved, TCP failed fast: nothing listening, no endpoints — or a policy reject. Check `probe_http_status_code`: 0 = never answered; 400/403/404 = reached, wrong expectation (right lane, wrong question). |
| 5.0 s timeout (= scrapeTimeout) | packet left blackbox, no answer: a **policy drop** (egress/ingress lane), not a dead endpoint. Every one of these targets had a Running pod behind a live Service when measured 2026-11-26. |

Measured 2026-11-26 on the same healthy target: `smp.simplex.svc:5223` → **1**, and
`http://smp.simplex.svc:5223/` (the shape `role: service` builds for a `tcp_connect`
module) → **0 in ~70 µs**. `1.1.1.1:53` also answers 0 in ~70 µs, which is the same
fingerprint from the other direction: blackbox egress is default-deny, so an
unlisted destination fails instantly rather than timing out.

### `role: service` and `tcp_connect` do not compose

Service discovery hands the target to blackbox as a URL (`http://<svc>:<port>/`). For
`module: tcp_connect` that is not a `host:port`, and the prober rejects it locally.
Use `targets.staticConfig` with an explicit `host:port`, and keep the module honest:
`http_2xx` wants a URL, `tcp_connect` wants a socket.

### The debt this section was written from — closed 2026-11-26

Measured 2026-11-26, live: **45 of 54 probe series read 0**. Closed the same day to
**3 of 47** by `odd/tasks/synthetic-probe-blindness.md` (one commit per namespace,
every series proven in both directions): missing pod `athanor.io/scrape-target`
labels (blackbox egress key), three missing namespace `metrics-scrape` labels,
unparseable `role: service` shapes for `tcp_connect`/`dns_udp`, wrong expectations
(http on TLS ports, GET / on metrics-only roots, S3 auth), and retired dead weight
(qbittorrent `replicas: 0`, orphan flux-operator Service, unanswerable ports).
The remaining 3 are recorded, not fixed: `blackbox-auth-vip` (intentional retirement
watcher, own rule) and the two `personal-site` twins (target `ImagePullBackOff`,
probe truthful). `SyntheticProbeBlindDebt` (`blind count > 3 for 30m`) guards the
census; `SyntheticProbeBecameBlind` guards the transition.
