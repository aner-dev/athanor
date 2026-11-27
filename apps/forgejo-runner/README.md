# Forgejo Runner

One daemon (`capacity: 2`), one registration. Expected live state: one `idle` registration per slot, zero offline orphans (verify with `mise run gt:agent -- api 'user/actions/runners'` plus `api 'admin/actions/runners'`). See [naming convention](../conventions/forgejo-runner-naming.md) and [ADR-069](../adr/069-runner-direct-service-bypass-gateway.md).

## Engine images (resource-optimal selection)

Pick the image per the SSOT (`docs/guides/ci-runner-images.md`):
`debian-slim` by default; `ubuntu-latest` / `ubuntu-noble` last resort;
`alpine` / `wolfi-base` only for sh-only + static-binary jobs. Never run on
Ubuntu what runs on Debian.

## Digest Reference

|Label|Digest|
|---|---|
|`ubuntu-latest` / `ubuntu-noble`|`sha256:40855cec2b9c603213835a3ad7c55185fb728fb529417d552a278f4006fe9070`|
|`alpine-latest`|`sha256:1af954b263c7f6ec166379b5147e608183282f6be17fb78a1001a3a2e937995e`|
|`debian-slim`|`sha256:db03dacebe6d71bf4d70e49a0bdd4a915e5847e161e2df816570bd7d5065d7bc`|
|`wolfi-base`|`sha256:10b4d2f998d05003b57748e857ebbaadad49647d3e67588666688882090bd3e6`|
|`gpu-latest`|`docker://forgejo.athanor.local/athanor/ci/gpu-runner@<digest>`|

`gpu-latest` is not usable until the placeholder digest becomes real (tracked
in the enhancements task file).

`debian-slim` is the CI engine: built from `apps/forgejo-runner/Containerfile`
with Node 20, mise and the gate toolchain baked in. The other three are the
bare upstream bases — rebuild before scheduling anything on them. Rebuild and
re-pin procedure: `docs/guides/ci-runner-images.md` §Rebuilding and re-pinning.

## Registration method

Offline CLI (`forgejo forgejo-cli actions register`) or Admin API POST —
never interactive UI clicks. Rationale: headless, reproducible, scriptable;
UI registration cannot run in a GitOps flow. One slot = one UUID/token pair
= one OpenBao entry; sharing a pair across daemons makes both fight over
`Declare`. Concrete agent path (no new CLI — `gt` 0.2.0 has no `runner`
subcommand): `gt api 'admin/actions/runners' -X POST -f name=<slot>
(never `--input @-` under `mise run`: stdin is not forwarded; `-f` builds
the JSON body without stdin), capture `uuid`/`token` into shell vars, seed
via `bao:converge -- --rotate <path>.runner_uuid --rotate <path>.runner_token
--rotate-external` (`host-seed.sh` refuses `k8s/*`, ADR-111 D6), then
`force-sync` the ExternalSecret and restart the daemon (see `gt-core`
SKILL.md step 8b). Scope default is Global (`/admin/...`, token needs
`write:admin` via a seed property); user scope only for a migration window.

## Migration / retire runbook

Migrate or retire a slot without ever leaving zero live runners:

1. List both scopes (`user/` + `admin/`); every `offline` row without a
   declaring daemon is a delete candidate after uuid-verify.
2. Replacement declares FIRST: register the new row, converge, force-sync,
   restart, and confirm the daemon logs `declared successfully` AND the new
   row reads `idle`.
3. Delete SECOND: dead rows by id (`-X DELETE`, `204` = gone), the old live
   row only after step 2 is green.
4. Steady state: one `idle` row per slot, zero `offline` rows.

## Networking strategy

The daemon talks directly to the Forgejo ClusterIP Service over plaintext
HTTP inside the cluster — never through the Gateway, whose Envoy path
breaks gRPC `Declare` with 403 (proven 2026-10-10). Both directions are
CNP-constrained on port `3000`; TLS still terminates at the gateway for
north-south traffic. See ADR-069.

## Resources and Logging

- **Resource requests/limits:** `requests: cpu: 300m, memory: 384Mi`,
  `limits: cpu: 1000m, memory: 768Mi` for `capacity: 2`. The daemon itself
  is lightweight; jobs run outside the pod via the podman socket, so pod
  limits never give jobs more RAM. See `docs/conventions/hardware-limits.md`
  for the sizing math.
- **Sampler sidecar:** `requests: cpu: 10m, memory: 32Mi`,
  `limits: cpu: 100m, memory: 64Mi` — a 15 s loop over one socket and one
  HTTP POST (see Observability Strategy). It adds nothing to the job budget.
- **Log configuration:** level `info` (`debug` for tracing), JSON format for
  VictoriaLogs ingestion (ADR-096).

## Storage Strategy

Runner state is transient. The data PVC holds only the `.runner` file;
job cache (`/tmp/actcache`) is container-ephemeral. No S3/RustFS backup:
credentials and config already live in etcd-backed secrets/configmaps.

## Observability Strategy

Daemon logs to stdout (shipped by the OTel collector filelog lane to
VictoriaLogs per ADR-096). The daemon itself exposes **no** metrics —
`forgejo/runner` 13.2.0 has neither a metrics endpoint nor a hook — so per-job
CPU and memory come from a SIDECAR sampler rather than a scrape:
`observability/sampler.py` reads the libpod stats of the job containers the
daemon runs on the host podman socket and pushes OTLP gauges to the in-cluster
collector (`otel-collector-agents.otel-collector.svc.cluster.local:4318`,
admitted on this side by `networking/cnp.yaml`). No credential is involved: it
reuses the socket the pod already mounts, under the same uid 1000.

Series — a contract shared by the alert and the dashboard, so rename all three
together:

| Series | Meaning |
|---|---|
| `forgejo_ci_job_cpu_cores` | cores in use, from the podman stats pre/post counter pair |
| `forgejo_ci_job_memory_working_set_bytes` | cgroup usage minus inactive file cache |
| `forgejo_ci_job_memory_limit_bytes` | cgroup limit |
| `forgejo_ci_sampler_jobs` | job containers that produced a reading this cycle |
| `forgejo_ci_sampler_heartbeat` | constant 1 — its absence is the failure signal |

Identity rides on the data points: `ci_task_id` (the runner's task id, kept
raw for the phase-2 join against the Forgejo API queue/setup/step timings) and
the raw `container_name`. Gauges, not counters: a job container is created and
destroyed, so CPU-seconds are derived with `integrate()` over the cores gauge
instead of a cumulative counter that would restart at zero.

`observability/rule.yaml` carries two heartbeat rules. `ForgejoCiSamplerSilent` uses `absent()` because a pushed series has no `up{job}` to test and silence is the failure mode. `ForgejoCiSamplerStale` uses `time() - timestamp(forgejo_ci_sampler_heartbeat) > 600` because `absent()` cannot see a hung loop that left its last sample behind. An idle CI queue is not a failure: the heartbeat is emitted every cycle. `observability/service-scrape.yaml` and `probe.yaml` stay deliberately empty: there is no listener to scrape (`vm-crd-standard.md` §5). Dashboard: the `ci-jobs` entry in the Grafana values.

`forgejo_ci_job_memory_limit_bytes` is emitted but has no dashboard panel on
purpose: the pilot asks what a job *uses*, not what headroom it had. It is the
series a capacity question would need, so it stays in the contract and in the
README table rather than being dropped and reinvented later.

The sampler's own logs go to the same VictoriaLogs lane (stderr, one line per
cycle that actually sampled a job; every failed cycle is logged).

**Script changes do not roll the pod.** The sampler ConfigMap is generated by
`configMapGenerator` with `disableNameSuffixHash: true` because the
HelmRelease mounts it by fixed name, so app-template's checksum cannot see its
content. After editing `observability/sampler.py`, restart the runner
deployment deliberately (`kubectl -n forgejo-runner rollout restart
deploy/forgejo-runner`) and confirm the new pod's log timestamp is current;
a frozen tail is not liveness. Automating that roll across the
kustomize→Helm→app-template boundary is a separate design decision, not a
follow-up to be assumed here.

## Security Strategy

Credentials (`RUNNER_UUID`, `RUNNER_TOKEN`) live in OpenBao, synced by ESO
hourly, read by the daemon only at startup (restart after rotation). The
runner is non-root, no privilege escalation, all capabilities dropped,
`seccompProfile: RuntimeDefault`. The podman socket mounts via hostPath by
design (namespace is `baseline`, not `restricted`).

## Scaling

Capacity-first: raise `capacity` on the existing slot before adding a slot.
A second daemon means a second registration, second credential ceremony, and
double host contention on this single node. See `hardware-limits.md`.

## Future Roadmap: AI & GPU Acceleration

When integrating local LLMs or hardware-accelerated pipelines into the CI engine:

1. **Scheduling Constraints:** compound label filtering (`runs-on: [docker, gpu]`) pins model evaluations to GPU-capable nodes.
2. **Cluster Runtime Configuration:** swap `runc` for the NVIDIA Container Toolkit OCI runtime wrapper (`nvidia-container-runtime`) inside K3s.
