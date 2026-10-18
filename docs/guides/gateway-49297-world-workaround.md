# Gateway `world` Workaround for Upstream cilium/cilium#49297

> **STATUS: TEMPORARY WORKAROUND — DO NOT NORMALIZE.** Every `world` entry added
> by this workaround exists ONLY because of the upstream Cilium bug below. Live
> state, the standing revert order, and the revert trigger live in
> `odd/tasks/fix-gateway-403.md` (SSOT). This guide is the durable explanation
> that survives the branch.

## Why `world` sits next to `ingress`

On the Gateway API data path, Cilium Envoy evaluates the upstream hop as
`reserved:ingress` (identity 8) toward a backend the ipcache resolves as
`reserved:world` (identity 2). No rule allows the ingress→world egress pair,
so Envoy's local filter returns `403 Access denied` (15-byte body,
`server: envoy`) before proxying — on EVERY route, while direct
port-forwards to backends return `200 OK`.

Proven live with `cilium monitor --type l7` paired with per-host curls:

```text
Request http from 0 ([reserved:ingress]) to 0 ([reserved:world]), identity 8->2, verdict Denied
```

Upstream: [cilium/cilium#49297](https://github.com/cilium/cilium/issues/49297)
(`kind/bug` + `sig/policy`, open at time of writing). The workaround — add
`world` alongside `ingress` in `fromEntities` on the route ports — was chosen
over widening Envoy egress because backend pod IPs are not externally
routable: the only exercisable path stays via the Gateway itself. Revert when
upstream ships the proper fix (`fromEntities: [ingress]` alone must suffice).

## Per-workload risk analysis

Common statement for all rows: any source carrying identity `world` (2) or
`ingress` (8) passes L3 on the listed ports. Practical exposure is LOW in
every case — pod IPs are not externally routable, so the only exercisable
path remains the Gateway — and no rule exposes secrets, vault data, or
tailnet keys; they only admit HTTP to already-public UI/API ports.

| Workload | File | Port(s) | Rule shape | What it concedes | Risk |
|---|---|---|---|---|---|
| forgejo | `apps/forgejo/base/networking/cnp.yaml` (rule 3) | 3000 (registry shares this backend) | in-place `world` added; pre-existing L7 allow-all untouched | world+ingress L3 on UI/API port | LOW |
| longhorn | `infrastructure/controllers/core/storage/longhorn/base/networking/cnp.yaml` | 80 + 8000 (both pre-existing in the rule; L7 allow-all untouched) | in-place `world` added | world+ingress L3 on UI ports | LOW |
| rustfs | `infrastructure/controllers/extended/storage/rustfs/base/networking/cnp.yaml` | 9000 + 9001 (both pre-existing; pure L4, no L7 before or after) | in-place `world` added | world+ingress L3 on S3 API + console | LOW |
| blocky | `infrastructure/controllers/extended/networking/blocky/base/networking/cnp.yaml` | 53 (DNS, ANY) + 4000 (UI) | in-place `ingress` added to a world-spanning rule | Envoy pods admitted to :53 DNS too — the only over-broad hunk; negligible, revert-covered. Follow-up: split :4000 into its own rule | LOW, with note |
| blocky-ui | `infrastructure/controllers/extended/networking/blocky-ui/base/networking/cnp.yaml` | 53 + 4000 (same shape as blocky) | same as blocky | same as blocky | LOW, with note |
| hubble-ui | `infrastructure/controllers/core/networking/cilium/base/networking/cnp.yaml` (`cnp-hubble-ui`) | 8081 pod port (Service :80) | parallel ingress+world rule, L7 allow-all; host/health rule untouched | world+ingress L3 on UI port | LOW |
| flux-operator | `infrastructure/controllers/core/system/flux-operator/base/networking/cnp.yaml` (rule 2b) | 9080 (matches `flux.athanor.local` HTTPRoute) | parallel rule; the :8200 envoy-pin untouched | world+ingress L3 on UI/API port | LOW |
| headscale | `apps/headscale/base/networking/cnp.yaml` (rule 1b) | 8080 (`vpn.athanor.local`) | parallel rule; `fromEndpoints: cilium-envoy` pin byte-identical | pin exclusivity ("ONLY envoy") relaxed one layer on a VPN control-plane port — heads the revert list | LOW, revert-first |
| openbao | `infrastructure/controllers/core/security/openbao/base/networking/cnp.yaml` (`cnp-openbao-ui-gateway-ingress`) | 8200 (`bao.athanor.local`) | parallel rule; envoy-pin byte-identical | same pin-exclusivity note on a secrets-manager port — heads the revert list | LOW, revert-first |

## F2 lane at `:9443` — bypass, not a fix (SUPERSEDED IN PLACE by F3: `protocol: TCP`)

> **STATUS UPDATE 2026-10-17 (`f31f3e44`) — the lane described below was rebuilt as pure L4.**
> The `TLS` + `tls.mode: Passthrough` listener and both `TLSRoute`s are GONE. Why the F2 shape
> failed is worth keeping: TLS-passthrough is **not** a datapath-only construct. cilium-envoy
> still handled it (a `tls_inspector` listener filter plus SNI-matched `tcp_proxy` chains,
> both visible in the CEC) and therefore still denied the upstream hop — exactly like the L7
> path it was meant to bypass; the observable symptom was a TCP connect followed by a reset
> right after ClientHello with `cilium-dbg monitor --type drop` showing nothing. What works is
> `protocol: TCP` + a `TCPRoute`, which cilium-envoy never sees at all (proof: the `ssh`
> listener on `:2222` has zero CEC entries and carries traffic end to end).
> Read every `TLS` / passthrough / SNI statement below as the historical F2 record. Current
> state and the corrected revert order live in `odd/tasks/fix-gateway-403.md`.
> See `docs/til/2026-10-17-cilium-gateway-tls-passthrough-still-uses-envoy.md`.

The F1 `world` halves are live at every layer (backend CNPs + ingress-entity
egress, verified in Envoy xDS) and an Envoy rolling restart changed nothing:
all 9 hosts still return the identical 8→2 deny. So the F1 theory is
insufficient and the HTTP L7 path stays unusable until upstream lands a real
fix. F2 restores Forgejo (UI + OCI registry + runners) through a path with
**no HTTP processing at all**:

- Gateway `forgejo-tls` listener (`TLS`, `:9443`, passthrough — SNI-shared by
  UI + registry, the documented Cilium pattern) + `TLSRoute`s. The old
  `:443` HTTPRoutes remain registered but are broken-harmless during F2
  (Forgejo no longer answers plain HTTP on :3000, so they 403); they are
  NOT an instant fallback and serve again only after the F2 revert.
- Forgejo serves TLS itself (`PROTOCOL=https`, wildcard mounted from a
  second cert-manager `Certificate` in ns `forgejo` — the Gateway never sees
  the key). `ROOT_URL` carries `:9443` so generated links work; revert it.
- Forgejo CNP rule 3 went pure-L4 (opaque TLS bytes do not survive an HTTP
  parser); runner daemon URL flipped to `https://ClusterIP:3000` (internal
  PKI trusted via the mounted bundle) and job image labels to `:9443`.
- CCNP gained the `world→:9443` downstream lane (L4).

### `ROOT_URL` carries `:9443` — runbook (Gap 3)

`ROOT_URL: "https://forgejo.athanor.local:9443/"` changes every link Forgejo
generates. Handle before/at cutover:

- Existing git remotes cloned from the non-port URL must gain `:9443`:
  `git remote set-url origin https://forgejo.athanor.local:9443/<org>/<repo>.git`.
  SSH transport on `:2222` is unaffected.
- OAuth applications registered under the old non-port redirect URI must be
  re-checked; callbacks/redirects now carry the port and old entries fail.
- Outbound webhooks now advertise `:9443` in their callback/payload URLs;
  consumers or receivers pinned to `:443` or scheme-only URLs need updating.

Already documented (unchanged): the two plaintext Flux Providers at
`flux-notification-forgejo.yaml:15,28` remain F3 (CA-trust) scope, the
blackbox probe loses content during F2 (`tcp_connect`, Gap 4), and podman +
browsers must use `:9443`.

### Runner image pulls — trust stores (Gap 2, static)

The daemon's `SSL_CERT_FILE`/`REQUESTS_CA_BUNDLE` (trust-manager bundle)
covers the daemon's own HTTPS client to Forgejo, used for registration.
Job image pulls are performed by the **host rootless podman** reached over
`DOCKER_HOST=unix:///run/user/1000/podman/podman.sock`, whose trust store is
the host's `~/.config/containers/certs.d/forgejo.athanor.local:9443/`
directory — NOT the mounted bundle. A pod restart or podman key rotation
therefore does not automatically follow the trust-manager Bundle; provision
the host dir separately. Live checks (user shell, after merge + Flux reconcile):

```text
kubectl exec -n forgejo deploy/forgejo-forgejo -- ls -l /data/gitea/https/
kubectl exec -n forgejo-runner deploy/forgejo-runner -- env | grep -E 'SSL_CERT_FILE|REQUESTS_CA_BUNDLE|DOCKER_HOST'
ls ~/.config/containers/certs.d/forgejo.athanor.local:9443/ca.crt
curl -k https://forgejo.athanor.local:9443/; podman login registry.athanor.local:9443
```

## What this means for agents (tea + registry)

Both agent-side clients break the same way during this outage — and neither
breakage is an auth problem, so do not mint logins or tokens to "fix" it:

- **`tea` has no login that reaches the cluster.** `tea logins list` shows only
  `codeberg` and `local`; there is no `athanor` login, and the `:443` HTTPRoutes
  described above are exactly what answers the `403 Access denied`. Reach Forgejo
  with `scripts/tea-forgejo.sh`: it ensures a port-forward to the in-cluster
  Forgejo ClusterIP, health-gates on `https://localhost:3000/api/healthz`, and
  injects `--login local --repo <slug>` after the subcommand. Because it rides
  the ClusterIP rather than this lane, it keeps working after the revert.
- **The registry follows the same split.** `.agents/skills/forgejo-registry`
  already owns the access matrix (canonical `registry.athanor.local` when the
  gateway is healthy; in-cluster Service DNS or a `localhost:3000` forward when
  it is not). Use that skill instead of inventing another hostname here.

Agent doctrine: `docs/guides/tea-agent-skills.md` §5 and
`docs/til/2026-10-18-tea-forgejo-clusterip-access.md`.

## Watching upstream

`scripts/check-upstream-49297.sh` (also `mise run upstream:cilium-49297`)
reports the issue state AND the locally running Cilium version. It is a
reporter, never a gate: a closed issue alone does not name the fix release
(the issue carries no milestone), and the revert additionally requires the
fix release running live plus green staging curls AFTER the revert. The
revert decision stays human — see the standing revert order in the tracker.

### Automation (so nobody has to remember)

The script has a `--cron` mode: silent when the state is steady, loud only
on the open→closed transition (or when the API itself is unreachable). Last
seen state lives in `${XDG_STATE_HOME:-~/.local/state}/cilium-49297.state`.
`NTFY_URL` is mandatory for scheduled runs — cron without a push endpoint
exits 2 instead of going quietly blind. Weekly workstation cron — Monday
11:00, appended to the log (install only AFTER this branch merges, so the
path exists in the long-lived checkout):

```cron
0 11 * * 1 NTFY_URL=https://ntfy.sh/<long-random-topic> /home/aner/workspaces/homelab/scripts/check-upstream-49297.sh --cron >> /home/aner/.local/state/cilium-49297.log 2>&1
```

Rules for the cron line: point at the long-lived checkout, never a worktree
(worktrees die); workstation cron, never in-cluster — the alert must survive
the gateway being broken. `NTFY_URL` goes in the crontab environment (see the
line above); the URL itself is runtime config and must never be committed.
Transition behavior is fixture-tested (alerts once on transition, silent on
steady weeks).

## What good looks like after the revert

`git diff` shows only removals of the hunks tagged
`WORKAROUND cilium/cilium#49297`; L1+L2 green; per-host curls green without
the workaround (proves the upstream fix holds on its own); commit
`revert(gateway): drop #49297 workaround, upstream fixed`. This guide file
is deleted as part of that revert.
