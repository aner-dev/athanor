# ODD Feature: SimpleX SMP + XFTP relay pilot (tailnet-only, dedicated CA)

Self-hosted SimpleX relay pair in-cluster: `smp-server` (message relay) + `xftp-server`
(file relay), reachable over LAN and the headscale tailnet on a static VIP, with a
dedicated per-service CA whose private key never enters the cluster.

## Objective

Replace the WhatsApp dependency with infrastructure this homelab owns: a relay pair whose
queues and file chunks live on hardware the operator controls, addressed by fingerprint
rather than by a domain. The clipboard bridge that motivated the work is a separate lane
(S6) and is NOT delivered here.

## Specs

- **S1** — "reemplazar Whatsapp para mi sync de clipboard de PC y mi mobile"
- **S2** — "mi mensajería pipeline en sí"
- **S3** — XFTP in scope: "Agregar XFTP en el mismo programa"
- **S4** — Dedicated per-service CA; `ca.key` kept outside the cluster in the OpenBao host
  plane. Signing SMP with the Athanor `pki_int` is REJECTED: a shared root degrades the
  client pin from "this exact relay" to "signed by my PKI", and rotating the 2.5y
  intermediate would strand every client.
- **S5** — Exposure is tailnet-only: VIP `192.168.100.246`, raw TCP, **no DNS name**.
  `https://smp.athanor.local` is rejected for three separate reasons: SMP is not HTTP
  (`smp://<fingerprint>@host:port`), `*.athanor.local` resolves only on-LAN (ADR-146:40
  keeps `override_local_dns: false`), and any path through Envoy breaks the pin
  (`websecure:443` terminates TLS; `TLS`+`Passthrough` still traverses Envoy).
- **S6** — The clipboard bridge (host-plane `wl-paste`/`wl-copy` against the CLI's
  WebSocket API) is a SEPARATE future lane. SimpleX has no clipboard sync; this feature
  delivers the relay as a verified transport only.
- **S7** — Measured upstream shape: `init` generates an offline CA plus an online server
  certificate; clients pin the CA fingerprint, therefore `init` runs EXACTLY ONCE per
  service and the log directory is the only irreplaceable state.

## Tasks

- [ ] T1 (S1-S7, route: parent, commit: this file): feature document as the lane's first commit.
- [ ] T2 (S7, route: parent): measure idle footprint of both daemons and the node's request
  headroom before sizing; record numbers in `docs/research/simplex-relay-workload-analysis.md`.
- [ ] T3 (S5, route: parent): author `apps/simplex/` — namespace, two HelmReleases
  (`smp`, `xftp`) for independent lifecycle, Services on `.246`, PVCs on
  `longhorn-strict-local`, CNP L4 (`fromEntities: world, host` per the forgejo `.243:2222`
  mold — no `rules.http` anywhere).
- [ ] T4 (S4, route: parent): contract proposal for the SMP queue-creation password
  (`contract:apply --dry-run`, human approves the diff, then converge + audit).
- [ ] T5 (S4, S7, route: parent, HIGH RISK item 1+3): `init`-once ceremony with an
  idempotency guard; capture the fingerprint; `ca.key` to the OpenBao host plane. The pod
  never sees the key.
- [ ] T6 (S7, route: parent): same ceremony for `xftp-server` (second CA, same mold).
- [ ] T7 (S7, route: parent): persistence proof — queues and chunks survive a pod restart;
  `restore_messages` replays the append-only log.
- [ ] T8 (route: parent): observability — container logs to VictoriaLogs plus a "relay
  down" alert; metrics are N/A with the reason recorded (neither daemon exposes them).
- [ ] T9 (S4, route: parent): convention for CA classes (browser-trusted /
  cluster-internal / client-pinned) — the OpenBao PKI plane has no ADR today.
- [ ] T10 (S5, route: parent): convention for raw-TCP exposure on a VIP — the gap
  `docs/conventions/lb-over-nodeport.md` left open.
- [ ] T11 (S1, S5, route: parent): `docs/guides/simplex-relay.md` + ADR for the dedicated
  CA and the tailnet-only exposure.
- [ ] T12 (S5, route: parent): activation line in `apps/kustomization.yaml`, gates L1-L4,
  CNP validation in the k3d lane.
- [ ] T13 (all, route: human + parent): acceptance by effect — text phone<->desktop, an
  image through the own XFTP, both surviving a restart, and a firing "relay down" alert.
  BLOCKED on the live ceremony, which is post-merge single-writer work.

## Constraints

- Inspect before mutating. Never print secret values; the CA key transit no transcript.
- Live cluster writes are post-merge single-writer work; pre-merge validation runs in k3d.
- Signed commits only (`git commit -S -s`), no AI attribution, no direct commits to `main`.

## Base verification (2026-11-26, HEAD aeee48894, branch pilot/smp-relay, clean tree)

- Branch is `0/0` against `forgejo/main`; `git merge-base --is-ancestor forgejo/main HEAD`
  PASS. No drift to reconcile before the first commit.
- Node `athanor-node-01` allocated: CPU **11860m (98%)** of ~12100m, memory **21896Mi (78%)**,
  limits 60800m / 76702Mi. Request headroom is ~240m CPU: sizing must fit in ≤50m or the pod
  schedules at the cost of something else.
- VIP pool `.240-.254`; `.240` external gateway, `.241` internal gateway, `.242` blocky,
  `.243` forgejo-ssh, `.244` headscale-plaintext, `.245` headscale-haproxy. `.246` is free.
- Precedent mold: `apps/headscale/base/service-plaintext.yaml:12-34` (LoadBalancer + static
  IP, raw TCP, "no TLS, no Envoy"). CNP L4 mold: `apps/forgejo/base/networking/cnp.yaml:152-160`.
- No SMP/SimpleX task, app, ADR or convention existed before this file (`rg -i 'smp|simplex'`
  over the tree: only a commented Blocky client group and two aspirational prose mentions).

## Log

- **L1** (operator, verbatim): "Estoy planeando un Simple X Chat Server Deployment. Lo que
  inicialmente inició como una necesidad de reemplazar Whatsapp para mi sync de clipboard de
  PC y mi mobile. Y también mi mensajería pipeline en sí. Así que podemos planear ese simple
  X Chat Deployment ODD para ejecutarlo después."
- **L2** (operator, verbatim): "cuantas resoruces va a demandar esto? y maintenance workload,
  complexity, etc. Hace ese analisis de 'workload' y .md documentalo y decimelo. Sera muy
  pesado? o ligero en CPU+RAM+storage?" / "2: ejecutálo de punta a punta"
- **L3** — Decision, XFTP: "Agregar XFTP en el mismo programa".
- **L4** — Decision, CA: "Dedicada + clave en OpenBao host plane (recomendado)".
- **L5** — Decision, clipboard: "Lane separada después del relay".
- **L6** — Decision, exposure (delegated to the orchestrator after reading the tailscale
  standard): tailnet-only VIP, no DNS name. Escape hatch (raw-TCP frontend on the VPS edge)
  stays a separate future lane gated on T13 evidence.
