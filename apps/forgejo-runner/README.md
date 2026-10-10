# Forgejo Runner

One daemon (`capacity: 2`), one registration. See [naming convention](../conventions/forgejo-runner-naming.md) and [ADR-069](../adr/069-runner-direct-service-bypass-gateway.md).

## Engine images (resource-optimal selection)

Pick the smallest image that satisfies the job's dependencies. Order of
preference: `wolfi-base` / `alpine-latest` first (musl, tiny), `debian-slim`
middle (glibc without Ubuntu weight), `ubuntu-latest` / `ubuntu-noble` last
resort (full toolchain, GitHub-compatible). Never run on Ubuntu what runs
on Alpine.

## Digest Reference

|Label|Digest|
|---|---|
|`ubuntu-latest` / `ubuntu-noble`|`sha256:008173c23f95b170204355c12626cb5a965d779a7e1283b09e9cffbb1bf33ca3`|
|`alpine-latest`|`sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6`|
|`debian-slim`|`sha256:3783cc01769c7b2b1b83a5c5ad96c815348e28ed7da68e2e3687004faa906251`|
|`wolfi-base`|`sha256:1d95114038f76513a9ace6fca107d5582b08c65981f81f61cb56bf7fd2ef216d`|
|`gpu-latest`|`docker://forgejo.athanor.local/athanor/ci/gpu-runner@<digest>`|

`gpu-latest` is not usable until the placeholder digest becomes real (tracked
in the enhancements task file).

## Registration method

Offline CLI (`forgejo forgejo-cli actions register`) or Admin API POST —
never interactive UI clicks. Rationale: headless, reproducible, scriptable;
UI registration cannot run in a GitOps flow. One slot = one UUID/token pair
= one OpenBao entry; sharing a pair across daemons makes both fight over
`Declare`. Full ceremony (register, full-set put, force-sync, restart) lives
in `odd/tasks/mise-runner-seed-hygiene.md`.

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
- **Log configuration:** level `info` (`debug` for tracing), JSON format for
  future Loki ingestion.

## Storage Strategy

Runner state is transient. The data PVC holds only the `.runner` file;
job cache (`/tmp/actcache`) is container-ephemeral. No S3/RustFS backup:
credentials and config already live in etcd-backed secrets/configmaps.

## Observability Strategy

Daemon logs to stdout (scraped when a node agent exists; Loki/Promtail are
planned, not deployed). No runner metrics; job success/failure comes from
Forgejo itself. The scrape/alert manifests under `observability/` are
scaffolding until the pipeline lands.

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
