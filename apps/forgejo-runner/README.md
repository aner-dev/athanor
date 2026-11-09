# Forgejo Runner

One daemon (`capacity: 3`), one registration. Expected live state: one `idle` registration per slot, zero offline orphans (verify with `mise run gt:agent -- api 'user/actions/runners'` plus `api 'admin/actions/runners'`). See [naming convention](../conventions/forgejo-runner-naming.md) and [ADR-069](../adr/069-runner-direct-service-bypass-gateway.md).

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
|`debian-slim`|`sha256:f4d13f9fb4155cbed42de8ce3bc90b96cdd5ab55a9236ef51c9bb2b13191c756`|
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
`Declare`. Full ceremony (register, full-set put, force-sync, restart) lives
in `odd/tasks/mise-runner-seed-hygiene.md`. Concrete agent path (no new CLI):
`gt api 'user/actions/runners' -X POST` with the body on stdin, then the
`host-seed.sh` stdin mold for `runner_uuid`/`runner_token` (see `gt-core`
SKILL.md step 8b). Needs a token with `write:user`; global (`/admin/...`,
`write:admin`) vs user scope is a pending human decision.

## Networking strategy

The daemon talks directly to the Forgejo ClusterIP Service over plaintext
HTTP inside the cluster — never through the Gateway, whose Envoy path
breaks gRPC `Declare` with 403 (proven 2026-10-10). Both directions are
CNP-constrained on port `3000`; TLS still terminates at the gateway for
north-south traffic. See ADR-069.

## Resources and Logging

- **Resource requests/limits:** `requests: cpu: 300m, memory: 384Mi`,
  `limits: cpu: 1000m, memory: 768Mi` for `capacity: 3`. The daemon itself
  is lightweight; jobs run outside the pod via the podman socket, so pod
  limits never give jobs more RAM. See `docs/conventions/hardware-limits.md`
  for the sizing math.
- **Log configuration:** level `info` (`debug` for tracing), JSON format for
  VictoriaLogs ingestion (ADR-096).

## Storage Strategy

Runner state is transient. The data PVC holds only the `.runner` file;
job cache (`/tmp/actcache`) is container-ephemeral. No S3/RustFS backup:
credentials and config already live in etcd-backed secrets/configmaps.

## Observability Strategy

Daemon logs to stdout (shipped by the OTel collector filelog lane to
VictoriaLogs per ADR-096). No runner metrics; job success/failure comes from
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
