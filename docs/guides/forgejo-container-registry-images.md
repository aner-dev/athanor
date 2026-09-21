# Seeded OCI Runner Images Reference

| Local Registry URI | Upstream Base | Primary Purpose |
| :--- | :--- | :--- |
| `forgejo.athanor.local/ci/wolfi-base:latest` | `cgr.dev/chainguard/wolfi-base:latest` | Minimal glibc security base. |
| `forgejo.athanor.local/ci/debian-runner:bookworm-slim` | `docker.io/library/debian:bookworm-slim` | Default pragmatic build environment. |
| `forgejo.athanor.local/ci/ubuntu-runner:noble` | `docker.io/library/ubuntu:noble` | General CI with broad package ecosystem. |
| `forgejo.athanor.local/ci/alpine-runner:latest` | `docker.io/library/alpine:latest` | Ultra-fast shell execution and static binaries. |
| `forgejo.athanor.local/ci/ubi9-runner:minimal` | `registry.access.redhat.com/ubi9/ubi-minimal` | Enterprise RHEL-compatible build targets. |
