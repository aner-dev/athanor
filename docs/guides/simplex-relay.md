# SimpleX relay pair — operator guide

How to run, onboard, back up and repair the self-hosted SimpleX relay pair in this homelab.
Authoring rules live in `docs/conventions/raw-tcp-vip-exposure.md` and
`docs/conventions/certificate-authority-classes.md`; the decision is ADR-153; the sizing
evidence is `docs/research/simplex-relay-workload-analysis.md`; the lane is
`odd/tasks/smp-relay-pilot.md`.

## 1. What this deploys, and what it does not

| Daemon | Namespace | Address the client uses | Holds |
| --- | --- | --- | --- |
| `smp-server` (message relay) | `simplex` | `smp://<fingerprint>:<queue-password>@192.168.100.246:5223` | Every queue of every contact, as an append-only log |
| `xftp-server` (file relay) | `simplex` | `xftp://<fingerprint>@192.168.100.247:8443` | Padded encrypted chunks, 48 h retention, 5 GB quota |

It does **not** deploy an HTTP surface, a UI, an identity-plane route or a DNS name. There is
nothing to log in to and nothing to reverse-proxy: the daemons terminate their own TLS and
clients trust them by pinned fingerprint.

## 2. Prerequisites before any client onboarding

- The phone is on the tailnet (or on the LAN). The relay has no public path: this is a
  deliberate pilot decision, and the deferred escape hatch is a raw-TCP frontend on the VPS
  edge — a separate lane, not a config flag.
- Android has exactly one `VpnService` slot: while the tailnet is up, Orbot cannot be.

## 3. First-install ceremony (post-merge, single writer)

The relay creates its own CA on first start. This ceremony is the one irreversible step in
the lane: **`init` must never run twice.**

1. Confirm the objects exist before touching anything:

   ```sh
   kubectl -n simplex get pvc,deploy,svc
   kubectl -n simplex get svc -o custom-columns='NAME:.metadata.name,VIP:.status.loadBalancer.ingress[0].ip'
   ```

   Expect both PVCs `Bound`, both Deployments `1/1`, and the two VIPs
   (`192.168.100.246`, `192.168.100.247`). An empty VIP means the LB IPAM request failed —
   stop and read the Service events; do not "fix" it by adding NodePorts.

2. Capture the identity from the init container log. The fingerprint is public: it is what
   clients pin, and it must be recorded in the tracker.

   ```sh
   kubectl -n simplex logs deploy/smp -c init-once | rg 'Fingerprint|Server address'
   ```

   The printed address contains the queue password. Treat **the whole string** as a
   credential: never paste it into git, an issue, or a chat transcript.

3. Move the CA private key out of the cluster and delete it from the volume. This is the
   step that makes the pin meaningful: whoever holds `ca.key` can mint a certificate your
   clients will accept as this relay.

   ```sh
   eval "$(mise run bao:auth)"
   kubectl -n simplex exec deploy/smp -c smp -- cat /etc/opt/simplex/ca.key \
     | bao kv put secret/host/simplex-smp ca_key=-
   kubectl -n simplex exec deploy/smp -c smp -- rm -f /etc/opt/simplex/ca.key
   ```

   The same for `xftp-server` (`/etc/opt/simplex-xftp/ca.key`, record `secret/host/simplex-xftp`).
   Never print the key; the pipe is the only path it should ever take. The
   deployments are `deploy/smp` and `deploy/xftp` (their `fullnameOverride`), with
   containers `smp` / `xftp` and the guard in `init-once`.

   **Ordering that matters:** start Longhorn backups of these volumes *after* this step,
   never before. A snapshot or backup taken in the window between first reconcile and the
   deletion keeps a copy of the CA key, which defeats the point of removing it. Unlinking
   is also not erasure: the blocks stay on the volume until the filesystem reclaims them,
   which is acceptable only because the volume never leaves this node — if it ever does,
   rotate the CA (a re-onboarding event) rather than shipping it.

4. Prove it by effect, not by pod status: add the server in a client, create a queue, send a
   message and receive it. A `Running` pod with a correct `printenv` proves nothing about a
   relay — the identity is the certificate, and the certificate is only real if a client
   accepts it.

## 4. Onboarding a client

In the SimpleX app: **Settings → Network & servers → SMP servers → Add server**, and paste the
`smp://` address. For files, add the `xftp://` address the same way. On the same phone, add
both; the relay chooses the XFTP server for file chunks.

Consequences worth knowing before you share the address with anyone: whoever holds the address
string can create queues on your relay, and the relay learns queue IDs and peer IPs — it never
learns message contents, which are end-to-end encrypted by the client.

## 5. Backup and restore

- **Back up** only the SMP volume (`longhorn-strict-local`, 5 Gi). It holds the queues, the CA
  certificate and the server certificate. The XFTP volume is transient by class: losing it
  breaks in-flight transfers only.
- **Restore drill**: restore the PVC into a scratch namespace, start the daemon there, and
  confirm queue count is non-zero in the start log (`notifications stored: …, queues: …`).
  A restore that only shows `Bound` is not a restore.

## 6. Rotation

| Rotate | Procedure | Client impact |
| --- | --- | --- |
| Server certificate | restore `ca.key` into `/etc/opt/simplex`, run `smp-server cert` (it reads the host from the ini; check `smp-server cert --help` for the flag set before relying on it), delete the key again, restart | none — the pinned CA is unchanged |
| Queue password | edit `smp-server.ini` on the volume, restart | existing queues keep working; only new queue creation uses the new value. The shared address string changes. **Unverified upstream behaviour** — confirm it on the first rotation rather than trusting this row |
| CA | `init` on a fresh volume | **full re-onboarding** on every device; treat as an incident |
| Image version | the Renovate lane, with the L2/L3 check pair before arming | none expected; verify with a round-trip |

## 7. Failure modes that look like something else

| Symptom | Cause | Fix |
| --- | --- | --- |
| Pod `CrashLoopBackOff` with `no HTTPS credentials` / `HTTPS server crashed` | `init` ran without `--disable-web`; the daemon builds a static site and dies without `web.crt` | delete the volume and re-run the ceremony — the fingerprint changes, so this is an incident, not a retry |
| Init container exits non-zero at `bind`/`bind: permission denied` | the generated ini still carries `port = 5223,443`; a non-root pod cannot bind 443 | the sed in the init guard must have run; verify `/etc/opt/simplex/smp-server.ini` says `port = 5223` |
| `MountVolume` / `FailedScheduling: Insufficient cpu` | the node runs at ~98 % CPU **requests**; this workload asks 25m per daemon | confirm the pod requests are still 25m/64Mi; do not raise them without freeing a request elsewhere |
| Client cannot connect although the pod is Ready | client is off the tailnet, or its tailnet is down | the relay is tailnet-only by decision (ADR-153) |
| Second `init` created a new fingerprint | someone deleted `smp-server.ini` but kept the volume | re-onboard every client; then add a marker so it does not happen again |

## 8. Observability, pillar by pillar

`docs/conventions/scrape-contract.md` section 7 owns the probe mechanics; this table is the
per-pillar verdict for **this** workload, and every row is a measurement rather than an
intention.

| Pillar | Verdict | Proof | Reversal condition |
|--------|---------|-------|--------------------|
| Metrics (application) | **N/A** | Neither daemon exposes a metrics endpoint: `/proc/net/tcp6` inside each pod shows `smp` listening on **5223 only** and `xftp` on **8443 only**. There is nothing to scrape, so no `VMServiceScrape` exists to be forgotten. | upstream adds a metrics listener; then a `scrape-service.yaml` + an inventory row |
| Metrics (synthetic) | **wired** | `probe_success{job=~"blackbox-simplex-.*"}` = **2**, and proven in both directions: scaling the Deployment to 0 turns it to 0 for the pair and fires `SimplexRelayDown` within 300 s; restoring it returns 1 and resolves the alert by 360 s. | if a probe reads 0 while the pods are Ready, read `probe_duration_seconds` first (microseconds = local reject, not reachability) |
| Logs | **automatic (Tier 1), pipeline repaired in this lane** | The OTel Collector DaemonSet reads `/var/log/pods/*/*/*.log` cluster-wide and needs nothing from the workload, so the relay's container logs flow with no manifest and no sidecar. What did *not* work: the collector's VictoriaLogs exporter addressed a Service that does not exist, so VictoriaLogs held **0 rows for 7 days** cluster-wide while answering `200` with an empty body. Repaired here; the proof by effect is `namespace:simplex` rows in VictoriaLogs after the merge. | if the query returns nothing again, check the exporter host against `kubectl -n victorialogs get svc` before touching the workload |
| Traces | **N/A** | The stack accepts OTLP on the collector (4317/4318, cluster-wide CNP), but there are **zero OTLP emitters** in the whole cluster: neither Haskell daemon carries an OTel SDK and neither HelmRelease sets an OTLP endpoint. A trace pillar with nothing to trace is packaging, not observability. | upstream ships OTLP, or a sidecar/proxy is chosen deliberately |
| Alerts | **wired** | `simplex.alerts` (house group shape) carries `SimplexRelayDown` (critical, 3 m, with an `absent()` arm) and `SimplexRelayFlapping` (warning, 10 m); the two `up`-based rules live with the synthetic plane in `synthetic-probe-rule.yaml`. Both directions proven as above. | — |
| Dashboard | **wired** | Grafana `uid: simplex-relay`, eight panels: reachability, round-trip duration, probe `up`, pods ready, restarts, working set against the measured 28.7/29.6 MB, firing alerts, and the fleet-wide blind-probe census. Every metric family was queried against VMSingle before it was drawn. | — |

### The one thing this workload taught the plane

Proving this relay's alerts took four fixes in a row, and each one appeared as the same
symptom: `probe_success = 0` against a healthy relay. The four layers are now written down
(`scrape-contract.md` section 7) along with the fingerprint that tells them apart. While
writing that section, the census it produced was worse than the incident: **45 of 54 probe
series in the cluster read 0**, all with microsecond durations, all silent because every
down rule keys on `up`. That debt is its own program; this lane records it as a series
(`athanor:synthetic_probes_blind:count`) and alerts on the transition instead of the total.

## 9. What is deliberately absent

`expire_messages_days` keeps the upstream 21-day default, the web/static site is disabled, no
metrics endpoint is exposed (log-based alerting only), and no HTTPRoute exists. Do not add any
of these "for convenience" without a decision: the first breaks nothing, the second is what
made the daemon crash, the third needs a scrape lane, and the fourth breaks the pin.
