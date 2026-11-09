# Fetch stack (operator workstation)

Self-hosted agent web-fetching: CRW/fastCRW (L2 extraction) + SearXNG (L3 metasearch).
Lane: operator workstation (podman rootless) — never cluster workloads, no Flux.
Skill: `fetch-strategy` (L0→L4, paid budget defaults to ZERO).

## Ports (keep quadlet, openrc service, and smoke.sh in sync)

| Service | Host | Container | Note |
|---|---|---|---|
| searxng | 8080 | 8080 (host network on systemd) | all interfaces by design (tailnet) |
| crw | 3001 | 3000 | `:3000` reserved by the forgejo kubectl port-forward |

## Secrets (names only — values live in the operator store, never in repo)

- `~/.config/searxng/settings.yml` from `searxng.settings.yml` template, `chmod 600`
  (secret_key rotated out-of-band; never commit a filled copy).
- `~/.config/fetch-stack/fetch-stack.env` from `env.example` (names only; CRW needs none).

## Autostart

- Artix/OpenRC (this host): `openrc/fetch-stack` — human install, needs root once
  (see the header of that file: `doas cp`, `rc-update add`, `loginctl enable-linger`).
  Cron `@reboot podman start searxng crw` stays as fallback until then.
- Arch/systemd (after migration): copy `*.container` to `~/.config/containers/systemd/`,
  then `systemctl --user daemon-reload && systemctl --user enable --now searxng.service crw.service`.

## Smoke

`./smoke.sh` (overrides: `CRW_URL=... SEARXNG_URL=... ./smoke.sh`).

## Recreate (if a container is ever deleted)

- CRW (proven 2026-11-09):
  `podman run -d --name crw --memory=2g -p 127.0.0.1:3001:3000 <image@digest from crw.container>`
- SearXNG persists; on a new host define it from `searxng.container`
  (registry image + `settings.yml` bind).

Rootless without cgroup delegation ignores `--memory` (known TIL); harmless here (CRW ~14 MB idle).
