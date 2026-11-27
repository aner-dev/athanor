# Fetch stack (operator workstation)

Self-hosted agent web-fetching: CRW/fastCRW (L2 extraction **and** search) +
SearXNG (L3 metasearch). Lane: operator workstation (podman rootless) — never
cluster workloads, no Flux. Skill: `fetch-strategy` (L0→L4, paid budget defaults
to ZERO).

**CRW is wired to SearXNG.** With `CRW_SEARCH__SEARXNG_URL` pointing at SearXNG,
CRW answers `/v1/search` with `scrapeOptions` — search plus extracted markdown in
one call, the same shape a metasearch-plus-scrape pair would produce. That is what
`fetch.sh search --content` uses. Without the variable, `capabilities.search`
reports `supported: false` and the content path degrades to plain links.

## Ports (keep quadlet, openrc service, and smoke.sh in sync)

| Service | Host | Container | Note |
|---|---|---|---|
| searxng | 8080 | 8080 (host network on systemd) | all interfaces by design (tailnet) |
| crw | 3001 | 3000 | `:3000` reserved by the forgejo kubectl port-forward |

Both containers join the **bridge network `fetch-stack`**: CRW reaches SearXNG as
`http://searxng:8080`. This is not optional — pasta (the rootless default) gives
each container its own netns, and `host.containers.internal` cannot reach a
service published only on the host loopback (measured: `Search backend
unreachable`). The service file creates the network if absent.

## Secrets (names only — values live in the operator store, never in repo)

- `~/.config/searxng/settings.yml` from `searxng.settings.yml` template, `chmod 600`
  (secret_key rotated out-of-band; never commit a filled copy).
- `~/.config/fetch-stack/fetch-stack.env` from `env.example` (names only; CRW needs none).

## Autostart

- Artix/OpenRC (this host): `openrc/fetch-stack` — human install, needs root once
  (see the header of that file: `doas cp`, `rc-update add`, `loginctl enable-linger`).
  Cron `@reboot podman start searxng crw` stays as fallback (idempotent: start on running exits 0).
- Arch/systemd (after migration): copy `*.container` to `~/.config/containers/systemd/`,
  then `systemctl --user daemon-reload && systemctl --user enable --now searxng.service crw.service`.

## Smoke

`./smoke.sh` (overrides: `CRW_URL=... SEARXNG_URL=... ./smoke.sh`).

## Recreate (if a container is ever deleted)

DNS is pinned on both (not host resolvers): boot-order race 2026-11-10
(containers beat tailscaled by 1s → 10s DNS → CRW 500s). blocky skipped:
boot-ordered too, and filtering can break page loads.

`./create.sh` does all of this idempotently (network, both containers, correct
order). The explicit commands:

- Network:
  `podman network create --driver bridge --subnet 10.89.7.0/24 --gateway 10.89.7.1 fetch-stack`
  (only if absent; `podman network exists fetch-stack` answers that)
- SearXNG:
  `podman run -d --name searxng --memory=2g --network fetch-stack -p 127.0.0.1:8080:8080 --dns=1.1.1.1 --dns=100.100.100.100 -v ~/.config/searxng/settings.yml:/etc/searxng/settings.yml:ro,Z <image@digest from searxng.container>`
- CRW:
  `podman run -d --name crw --memory=2g --network fetch-stack -p 127.0.0.1:3001:3000 -e CRW_SEARCH__SEARXNG_URL=http://searxng:8080 --dns=1.1.1.1 --dns=100.100.100.100 <image@digest from crw.container>`

CRW must start **after** SearXNG: it probes the search backend at boot and logs
`search backend unreachable` if it is not up yet (it recovers on the next call,
but the log line is a false alarm worth avoiding).

Rootless without cgroup delegation ignores `--memory` (known TIL); harmless here (CRW ~14 MB idle).

## Engine presence probe (T4 feed)

`probe.sh` runs the fixed query set × 7 engines and appends one JSON line per
(query, engine) to `${XDG_STATE_HOME:-$HOME/.local/state}/fetch-stack/engine-probe.log`
(override with `PROBE_LOG`). Empty results are logged as presence misses;
exit is 0 if the stack answered at least once, 1 only when unreachable.
Cron (daily, main checkout):
`30 6 * * * /home/aner/workspaces/homelab/containers/fetch-stack/probe.sh >/dev/null 2>&1`
Install the cron line only after this file exists on `main` (post-merge).
Read back: `jq -s 'group_by(.engine) | map({engine: .[0].engine, runs: length, hits: map(select(.results > 0)) | length})' <log>`
