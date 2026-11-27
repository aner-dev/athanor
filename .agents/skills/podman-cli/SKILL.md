---
name: podman-cli
description: "Trigger: podman, podman run, container CLI, x509 certificate signed by unknown authority, manifest unknown, register runner. One-shot workstation containers for agent ceremonies with host CA trust and non-interactive flags."
license: Apache-2.0
metadata:
  author: gentleman-programming
  version: "1.0"
---

## Activation Contract

Use when an agent needs a one-shot container on the workstation: Forgejo
runner registration, image or entrypoint probing (`--help`), CRI-adjacent
debugging. Never for builds, pushes, or long-running services (those are repo
pipelines, not workstation containers).

## Hard Rules

- Always `--rm`; never leave containers behind.
- Always `--no-interactive` (or equivalent) for command flows; never rely on
  TTY prompts — the agent cannot answer them.
- Image refs are exact: `code.forgejo.org/forgejo/runner:13.2.0`. A path
  segment is NOT a tag (`.../act_runner:linux-amd64` does not exist and fails
  with `manifest unknown`). Resolve the image from the repo manifest first.
- `register` is deprecated upstream. Flag sets differ per subcommand: `daemon`
  uses `--url`, `register` uses `--instance`. Check `--help` per subcommand.
- TLS: the container has its own CA store. Host trusts the target (browser and
  UI work) but container fails with `x509: certificate signed by unknown
  authority` means the bundle is missing inside: mount the host bundle with
  `-v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro`
  and/or `-e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt` (Go honors it).
  Never `--tls-verify=false` against a name you must trust (registry auth,
  runner registration).
- Registration tokens are single-use and shown once. Container failed BEFORE
  contacting the server (pull error): token unspent, reuse it. Server rejected
  it (401, `unregistered runner`): mint a fresh one.

## Decision Gates

| Need | Action |
| --- | --- |
| Runner register | `podman run --rm <image> forgejo-runner register --no-interactive --instance https://forgejo.athanor.local --token <UI> --name <n> --labels debian-slim` |
| Probe flags | `podman run --rm <image> <cmd> --help` |
| x509 in container, host OK | Mount host CA bundle (above), retry |
| x509 on host too | Stop: gateway or PKI lane, not a podman problem |

## Execution Steps

1. Resolve the exact `image:tag` from the repo manifest; never guess.
2. Build the command with `--rm` plus `--no-interactive`; mount the CA bundle
   when hitting TLS endpoints.
3. Report back only the error KIND (pull failure, 401, x509, registered).
   Token values stay in the operator shell.

## Output Contract

Return: image used, exit status, error kind. Never return token values.

## References

- `apps/forgejo-runner/base/helm-release.yaml` — pinned runner image, daemon
  args, CA bundle env convention.
- `docs/conventions/host-credential-standard.md` — the one KeePassXC pop-up
  rule (values never transit the agent).
