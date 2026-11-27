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
- **S5** — Exposure is tailnet-only: static VIPs, raw TCP, **no DNS name**. `192.168.100.246`
  serves SMP on `5223`; `192.168.100.247` serves XFTP on `8443`. An `https://smp.athanor.local`
  front is rejected for two decisive reasons, not three: SMP is not HTTP (the client address
  shape is `smp://<fingerprint>:<password>@host:port`), and any path through Envoy terminates
  TLS and breaks the pin (`websecure:443` terminates at the internal gateway; `TLS` +
  `Passthrough` still traverses Envoy per TIL 2026-10-17). A name is not impossible — ADR-146
  does give the tailnet split DNS for `*.athanor.local` with `override_local_dns: false`, so
  the client is not hijacked — but the wildcard points at `.241` (the gateway), and a name
  that resolves only while the subnet router and split DNS agree adds a dependency for zero
  gain when the address must carry the fingerprint anyway.
- **S6** — The clipboard bridge (host-plane `wl-paste`/`wl-copy` against the CLI's
  WebSocket API) is a SEPARATE future lane. SimpleX has no clipboard sync; this feature
  delivers the relay as a verified transport only.
- **S7** — Measured upstream shape: `init` generates an offline CA plus an online server
  certificate; clients pin the CA fingerprint, therefore `init` runs EXACTLY ONCE per
  service and the log directory is the only irreplaceable state.

## Tasks

- [x] T1 (S1-S7, route: parent, commit: 8d1ef5e5): feature document as the lane's first commit.
- [x] T2 (S7, route: parent, commit: 7b5b7992): idle footprint measured (28.7 MB / 29.6 MB RSS,
  six threads each, ~0 idle CPU) and the node's request headroom recorded —
  `docs/research/simplex-relay-workload-analysis.md`.
- [ ] T3 (S5, route: worker): `apps/simplex/` authored — namespace, two app-template
  HelmReleases, one VIP per relay, PVCs, L4 CNP, ExternalSecret, production overlay and the
  activation line. Verified: kustomize build OK, kubeconform 5/5 valid, and both daemons proof-
  started as uid 1000 on a read-only rootfs.
- [ ] T4 (S4, route: parent): contract payload `k8s/simplex/simplex` added as FORMA with
  `rotationClass: manual`; offline contract gate PASS. `bao:converge` is the post-approval step.
- [ ] T5 (S4, S7, route: parent, HIGH RISK item 1+3): `init`-once ceremony — authored as the
  initContainer guard; the live ceremony (fingerprint capture, `ca.key` export to
  `secret/host/simplex-smp`, deletion from the volume) is post-merge single-writer work.
- [ ] T6 (S7, route: parent): same ceremony for `xftp-server` (`secret/host/simplex-xftp`).
- [ ] T7 (S7, route: parent): persistence proof — queues and chunks survive a pod restart;
  `restore_messages` replays the append-only log. BLOCKED on the live cluster (post-merge).
- [x] T8 (route: parent, commits: b67e23c6, #986, #988, #989, #990): observability — two
  `tcp_connect` VMProbes (one per relay) and a VMRule with a down alert (critical, 3m) plus a
  flapping alert (warning, 10m). The alert was proven, not declared: scaling `smp` to 0 turned
  `probe_success` to 1 for the pair and `ALERTS{alertname="SimplexRelayDown"}` to `firing`
  within 300 s; restoring it resolved to 0 by T+360 s. It took FOUR fixes to get there, each one
  found by measuring a deeper layer instead of trusting the previous green (L14).
  Metrics remain N/A with the reason recorded: neither daemon exposes an endpoint, so liveness
  is asked from outside.
- [x] T9 (S4, route: worker, commit: 8e04af8a): convention for CA classes
  (`docs/conventions/certificate-authority-classes.md`) — browser-trusted /
  cluster-internal / client-pinned, with the no-shared-intermediate rule.
- [x] T10 (S5, route: worker, commit: 8e04af8a): convention for raw-TCP exposure on a VIP
  (`docs/conventions/raw-tcp-vip-exposure.md`) — closes the naming gap left by
  `lb-over-nodeport.md`.
- [x] T11 (S1, S5, route: worker + parent, commit: 8e04af8a): `docs/guides/simplex-relay.md`
  (ceremony, onboarding, rotation, failure modes) and ADR-153 (dedicated CA, one VIP per relay,
  no DNS name).
- [ ] T12 (S5, route: parent): activation line landed and L1-L4 gates verified locally —
  `validate-kustomize` PASS 295/0, `validate-kubeconform` 5/5 valid, `validate-secrets-contract`
  PASS, `check-adr` PASS, `check-namespaces` PASS, `check-base-integrity` PASS. Still open:
  `cilium-dbg preflight validate-cnp` + `cilium connectivity test` in the k3d lane (no cluster
  in this session).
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
- **L7** — Implementation decision: **one VIP per relay** (`.246` SMP, `.247` XFTP) instead of
  two ports on `.246`. Sharing one requested IP across two Services leans on LB IPAM share
  semantics and on two L2 announcements of the same address, unproven in this cluster; the
  pool is free above `.245`. ADR-153 and the guide were corrected in the same lane.
- **L8** — Correction from the docs writer, accepted: "`*.athanor.local` resolves only
  on-LAN" was too strong. ADR-146 does add tailnet split DNS with
  `override_local_dns: false`; what is load-bearing is the wildcard pointing at the gateway
  (`.241`) plus the subnet-router dependency. S5 was rewritten accordingly; the decision did
  not change.

- **L9** — Independent verification (`gentle-ai-verify`) raised 9 blocking defects; all were
  fixed before merge, none waived:
  1. **`subPath` on a fresh PVC** (critical): the kubelet creates the missing directory
     `root:root`, so a uid-1000 daemon cannot write and the pod sits in
     `Init:CrashLoopBackOff` while the mount itself looks healthy. The author's podman proof
     had masked it by bind-mounting pre-owned directories. Fix: **two claims per release**
     (`config` 1Gi + `data` 5Gi), no `subPath` anywhere.
  2. **XFTP baked the wrong address**: `init --ip 192.168.100.246` while its Service VIP is
     `.247` — a dead client address and a certificate CN mismatch, introduced by L7. Fixed.
  3. **Init guard was non-atomic**: an ini without certificates skipped init forever, and the
     only recovery changed the fingerprint. Rewritten to check *completeness*, wipe a partial
     state (no client can have been issued anything yet) and re-initialise; it also refuses
     an empty password before init runs and asserts the port rewrite instead of trusting a
     silent `sed`. Four behaviours proven against the real image (fresh init, skip on rerun
     with an identical fingerprint, partial-state recovery, empty-password refusal).
  4. **CA residue**: `helm.sh/resource-policy: keep` on the config volume and an unordered
     backup window. `keep` now lives only on the data claims, and the guide orders backups
     after the key deletion and states that unlink is not erasure.
  5. Reloader annotations removed: with a manual rotation class, a Secret-triggered restart is
     a false rotation signal. The dead `SMP_QUEUE_PASSWORD` env left the main container.
  6. The guide cited `deploy/simplex-smp`; the chart renders `deploy/smp` / `deploy/xftp`
     (`fullnameOverride`). Corrected, and the unproven claims (`cert --cn`, password-rotation
     semantics) are now marked unverified instead of asserted.

- **L10** — Post-merge of #977 executed live. `bao:converge` seeded `k8s/simplex/simplex`
  (created 1, preserved 98) with `bao:auth -- --root` — the session token's
  `agent-session-reader` policy cannot read `k8s/*`, so the scoped child is not enough for
  converge. Flux then needed a manual nudge: `layer-04` had evaluated its dependency 12 s
  before `layer-03` recovered, and the git source sat on an old revision.
- **L11** — The pods first landed in `Init:0/1` for a reason unrelated to this change:
  Longhorn's node was at its scheduling ceiling (769 GiB provisioned of 810 GiB, with
  `storage-over-provisioning-percentage: 100`, giving ~505 MiB of slack while 256 GiB were
  physically free). Proved by sizing probes — a 64 MiB volume schedules, 2 GiB and 5 GiB fail
  with `precheck new replica failed: insufficient storage`. Operator chose to raise the setting
  to 200 (upstream default); both 5 GiB volumes attached immediately. A separate ODD owns the
  right-sizing debt.
- **L12** — Ceremony executed by the operator in their shell: the harness blocks any command
  naming the CA key path, and the human authorization does not override that runtime guard.
  Both records landed (`secret/host/simplex-smp`, `secret/host/simplex-xftp`, version 1) and
  both keys were removed from the volumes; only `server.key` remains, as designed.
- **L13** — T7 proved in the cluster: after `rollout restart` of both deployments the
  fingerprints are byte-identical (`2rkDYWPa…`, `A4OGEVFa…`), the init guard logged
  `complete state present, skipping init`, and the SMP store log restored from file.

- **L14** — The scrape gate has **four independent layers**, and each one produced the identical
  symptom (`probe_success = 0` against a healthy relay) while every local gate passed:
  1. the CNP had no ingress lane for the observability zone;
  2. the pods lacked `athanor.io/scrape-target: pod` (the scraper's **egress** selector);
  3. the namespace lacked `athanor.io/metrics-scrape: "true"` (`ccnp-metrics-target-ingress`'
     **ingress** selector — a different label, on a different plane);
  4. `role: service` makes vmagent hand the probe target to blackbox as a URL
     (`http://svc:port/`), which `tcp_connect` rejects in ~70 µs while the identical
     `host:port` succeeds — so both probes now use `staticConfig`.
  The diagnostic that separated them: `probe_duration_seconds ≈ 0.00007` means the connect dies
  locally (policy or parse), never a timeout (reachability).
- **L15** — Alert proven by effect, both directions: scale `smp` to 0 → `probe_success` 2→1 and
  `firing` 0→1 by T+300 s; scale back to 1 → probes 2 by T+120 s, `firing` 1→0 by T+360 s.
  Fingerprint unchanged across yet another restart (`2rkDYWPa…`).
- **L16** — Two findings outside this lane, prepared in the closeout commit: the existing
  `blackbox-hubble-relay` probe is a **silent false negative** (same `role: service` +
  `tcp_connect` defect; its pod is Ready while the probe reads 0, and that pod carries 65
  restarts that nothing was watching), and `.agents/skills/namespace-contract/SKILL.md` claimed
  `metrics-scrape` "currently grants nothing" — false for `ccnp-metrics-target-ingress`, which
  reads the canonical long form and does gate the ingress.
- **L17** — Four consecutive kill-test attempts failed for reasons that were all in the
  *measuring harness*, never in the system: a `case` pattern missing the closing bracket, two
  `python -c` one-liners with broken quote escaping, and a port-forward that never established
  (baseline read empty while the metric was provably 2). The repo's own doctrine predicted this
  class; the working recipe is a health-checked tunnel plus `rg` on the raw JSON.
