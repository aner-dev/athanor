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
  **Executed 2026-11-28 on `smp-config`** (the volume that holds the pinned identity):
  `VolumeSnapshot` → PVC from that data source → mount → compare the restored `fingerprint`
  against the live one. Result: **matched byte for byte**, so a lost volume no longer means
  re-onboarding every client. Drill artefacts (pod, PVC, snapshot) were deleted afterwards.
  Two traps this cost, both worth knowing before the next drill:
  - A `VolumeSnapshot` must live in the **same namespace as the PVC restored from it**; a
    snapshot in `simplex` cannot provision a claim in another namespace, and the provisioner
    reports it as `volumesnapshots… "<name>" not found` — which reads like a missing snapshot,
    not a namespace mismatch.
  - A drill pod in `simplex` must satisfy `restricted` PSS (`runAsNonRoot`, `drop: [ALL]`,
    `seccompProfile`), or the API server refuses the pod and the PVC then sits in
    `Pending` waiting for a consumer that will never come.

## 6. Rotation

| Rotate | Procedure | Client impact |
| --- | --- | --- |
| Server certificate | restore `ca.key` into `/etc/opt/simplex`, run `smp-server cert` (it reads the host from the ini; check `smp-server cert --help` for the flag set before relying on it), delete the key again, restart | none — the pinned CA is unchanged |
| Queue password | §6.1 below — it is a two-surface change, not an ini edit | existing queues keep working; only new queue creation uses the new value. The shared address string changes. **Unverified upstream behaviour** — confirm it on the first rotation rather than trusting this row |
| CA | `init` on a fresh volume | **full re-onboarding** on every device; treat as an incident |
| Image version | the Renovate lane, with the L2/L3 check pair before arming | none expected; verify with a round-trip |

### 6.1 The queue password is a two-surface rotation

The password gates queue creation (`[AUTH] create_password` and `[AUTH] new_queues` in
`smp-server.ini`). It is the only admission control on the relay, and it is embedded in the address
string every client stores: `smp://<cert-fingerprint>:<create-password>@<host>`.

**Two surfaces hold it, and touching one alone fails in opposite directions:**

| Surface | If you change only this | Why |
| --- | --- | --- |
| OpenBao `queue_password` | **nothing happens** | the live value is the one baked into the ini at `init`; converging the secret does not rewrite it (`contracts/contract.yaml`, `rotationClass: manual`) |
| The ini on the volume | **a future re-init resurrects the old value** | `init` regenerates the ini from `SMP_QUEUE_PASSWORD`; OpenBao would still hold the leaked string |

So the order is fixed: **OpenBao first, then the ini, then restart.** Never the reverse.

**Before starting**, record these three, because they are the only way to tell a clean rotation
from one that silently broke messaging:

1. the current fingerprint (`smp-server` start banner, or `/etc/opt/simplex/fingerprint`) — it must be
   **unchanged** afterwards, or something re-initialised and every client is stranded;
2. the current queue count (`STORE: … queues: N` in the log) — it must not drop;
3. one working conversation on a client, so "still works" has a subject.

**Sequence**

1. **Back up the ini inside the volume**: `cp /etc/opt/simplex/smp-server.ini
   /etc/opt/simplex/smp-server.ini.bak.<UTC timestamp>`. This is the rollback, and it is the step
   people skip.
2. **Rotate the OpenBao field** through the contract (`docs/conventions/external-secrets-contract.md`,
   `mise run bao:converge` after editing FORMA). One `mise run bao:auth` unlock per shell covers the
   whole step. The value is never printed, never passed in `argv` and never echoed — a value in
   `argv` is visible to `ps` and lands in shell history.
3. **Patch the ini in place**, reading the new value into the process from stdin rather than the
   command line, then restarting the ExternalSecret-backed pod is **not** enough: the init guard sees
   complete state and exits, so it will not rewrite the ini for you. Verify the file changed by
   comparing a hash of the field, not by printing it.
4. **Restart** (`kubectl -n simplex rollout restart deploy/smp`). This is a **dark window** on the VIP:
   the Service is `Recreate` with one replica, so 443 and 5223 go down together. Announce it.
5. **Verify by effect, in this order** — a pod that restarted proves nothing:
   - the fingerprint in the new banner equals the one recorded before;
   - an **existing** conversation still fetches and sends (this is the unverified behaviour in the
     table above, and the reason the rollback exists);
   - a **new** queue is created from a client using the **new** address;
   - `queues: N` is not lower than the recorded baseline;
   - the store shows no plaintext credential for the new value (the collector redaction covers it —
     confirm by querying the shape, never the value).
6. **Update every client** with the new address string. Until this is done those clients can still
   read their existing queues but cannot create new ones; a phone that is never updated becomes a
   client that cannot start a new contact.

**Rollback**: restore `smp-server.ini.bak.<timestamp>` and restart. The old address works again, so a
failed rotation costs one dark window and nothing else — **provided step 1 ran**.

**What this costs, so the decision is not made blind**: one dark window, and every client re-pasted.
That is why the right moment is a restart that was going to happen anyway (an image bump, a config
change), not a fresh one.


## 7. Failure modes that look like something else

| Symptom | Cause | Fix |
| --- | --- | --- |
| Pod `CrashLoopBackOff` with `no HTTPS credentials` / `HTTPS server crashed` | `init` ran without `--disable-web`; the daemon builds a static site and dies without `web.crt` | delete the volume and re-run the ceremony — the fingerprint changes, so this is an incident, not a retry |
| Init container exits non-zero at `bind`/`bind: permission denied` | the generated ini still carries `port = 5223,443`; a non-root pod cannot bind 443 | the sed in the init guard must have run; verify `/etc/opt/simplex/smp-server.ini` says `port = 5223` |
| `MountVolume` / `FailedScheduling: Insufficient cpu` | the node runs at ~98 % CPU **requests**; this workload asks 25m per daemon | confirm the pod requests are still 25m/64Mi; do not raise them without freeing a request elsewhere |
| Client cannot connect although the pod is Ready | client is off the tailnet, or its tailnet is down | the relay is tailnet-only by decision (ADR-153) |
| Second `init` created a new fingerprint | someone deleted `smp-server.ini` but kept the volume | re-onboard every client; then add a marker so it does not happen again |

- **The phone says the XFTP connection test failed, and the network is innocent.** Check the
  daemon's own log before touching the client: `withFile: does not exist` under
  `/var/opt/simplex-xftp/files` means the file directory is missing. `xftp-server init -p` records
  the path in the ini but does not create the directory, so every upload dies at the first write
  while TLS, the certificate pin and the auth all succeeded. Measured 2026-11-26 from a real client
  attempt: `Transport.hs:207 receiveFile error`. The init guard now creates it idempotently,
  before the completeness check, so it also runs on a restart with complete state.

## 8. Observability, pillar by pillar

`docs/conventions/scrape-contract.md` section 7 owns the probe mechanics; this table is the
per-pillar verdict for **this** workload, and every row is a measurement rather than an
intention.

| Pillar | Verdict | Proof | Reversal condition |
|--------|---------|-------|--------------------|
| Metrics (application) | **N/A** | Neither daemon exposes a metrics endpoint: `/proc/net/tcp6` inside each pod shows `smp` listening on **5223 only** and `xftp` on **8443 only**. There is nothing to scrape, so no `VMServiceScrape` exists to be forgotten. | upstream adds a metrics listener; then a `scrape-service.yaml` + an inventory row |
| Metrics (synthetic) | **wired** | `probe_success{job=~"blackbox-simplex-.*"}` = **2**, and proven in both directions: scaling the Deployment to 0 turns it to 0 for the pair and fires `SimplexRelayDown` within 300 s; restoring it returns 1 and resolves the alert by 360 s. | if a probe reads 0 while the pods are Ready, read `probe_duration_seconds` first (microseconds = local reject, not reachability) |
| Logs | **proven** | Tier 1 is automatic (the OTel DaemonSet reads `/var/log/pods` cluster-wide, no manifest and no sidecar in the workload), and the pipeline that was silently storing nothing is now fixed and proven by effect: after a rollout of `smp`, VictoriaLogs returns **35** rows for `namespace:simplex` within 15 minutes, carrying `k8s.namespace.name=simplex` in the stream labels, and the store's OTLP insert counter moved from 0 to **615**. | if the query returns nothing again, read `vl_http_requests_total` before touching the workload, and check the collector's `supplementalGroups` |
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
