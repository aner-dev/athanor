# X402 image glibc fix
Status: Active. Date: 2026-11-24 (last Status change).
Branch `fix/x402-image-glibc` based on `forgejo/main`.
Lane: L2-L3 local (Containerfile and manifest build; live rollout after merge).
Risk: none

## Specs

- **S1** `/app/x402-facilitator: /lib/x86_64-linux-gnu/libc.so.6: version GLIBC_2.38 not found`
- **S2** Build the facilitator inside a bookworm-compatible Rust stage and run it on the existing pinned `debian:bookworm-slim` base.
- **S3** Publish a new immutable registry tag/digest and update both HelmRelease image pins without exposing credentials.

## Tasks

- T1 (S1-S2) — Replace the binary-copy Containerfile with a multi-stage build that compiles from `src/x402-facilitator` inside a pinned bookworm Rust image. Route: writer worker. Status: pending. Commit: pending.
- T2 (S1-S3) — Build/push image to the canonical Forgejo registry, measure digest, update HelmRelease pins. Route: parent inline. Status: pending. Commit: pending.
- T3 (S1-S3) — PR, CI, merge, forced Flux reconcile and live pod/health proof. Route: parent inline. Status: pending. Commit: pending.

## Log

- L1 (evidence, 2026-11-24): live pod `x402-facilitator-testnet-85586bc74b-9qk68` CrashLoopBackOff with `GLIBC_2.38 not found` on `debian:bookworm-slim`.
- L2 (registry push, 2026-11-24): published `athanor/x402-facilitator:glibc-bookworm-6cdf127282f5`, digest `sha256:0f37fe3839b67338fd4487054a25a00031acc7b456f862dc1b1907e9d4600ce2`. Method: podman docker-save → gzip layers → Docker Registry v2 POST/PUT blob uploads and manifest PUT, all via `curl --resolve` for `forgejo.athanor.local:443` and `registry.athanor.local:443` → `192.168.100.241`; scoped `write:package` bearer token sourced from the existing `$HOME/.docker/config.json` auth via `curl --config -`, never printed or persisted; no host DNS change. Verified by GET manifest (200, `Docker-Content-Digest` matches sha256 of exact bytes); scratch shredded.
