# SimpleX relay pair — workload, resource and maintenance analysis (measured)

Snapshot `2026-11-26`, HEAD `8d1ef5e5`, lane `pilot/smp-relay`. Every number below was
measured on the athanor host against the published images, not estimated from upstream
prose. Daemons: `simplexchat/smp-server:v7.1.0` and `simplexchat/xftp-server:v7.1.0`.

Scope: the two relay daemons only. The clipboard bridge is a separate lane
(`odd/tasks/smp-relay-pilot.md`, S6).

## 1. What was measured, and why the obvious tool lied

First attempt used `podman stats --no-stream`, which reported **five different containers
with byte-identical values** (two at `112.3MB / 29.31GB`), `1325` PIDs for a single-process
container, and `49588%` CPU. The container cgroup is not isolated: rootless podman here
shares the user slice, so `memory.current` inside the container read `7.2 GB` and
`cpu.stat` implied ~3 cores for an idle relay. **Those readings are false, not ambiguous.**

Authoritative source used instead: the container's main process via
`/proc/<pid>/status` (`VmRSS`, `VmHWM`, `Threads`) and `/proc/<pid>/stat` (`utime+stime`
delta over 10 s). A future probe script for this class of workload must read `/proc`, never
`podman stats`.

## 2. Measured footprint

| Component | Image on disk | Idle RSS | Peak RSS | Threads | Idle CPU (10 s) | On-disk state |
| --- | --- | --- | --- | --- | --- | --- |
| `smp-server` v7.1.0 | 243 MB | 28.7 MB | 29.0 MB | 6 | 1 tick (~0.1 % of one core) | 48 KB config + store log |
| `xftp-server` v7.1.0 | 247 MB | 29.6 MB | — | 6 | 0 ticks | 48 KB config + chunk dir |
| **Pair** | **490 MB** | **58.3 MB** | ~59 MB | 12 | ~0 | ~100 KB + chunks |

Both are Haskell RTS processes; the thread count is the runtime's capability set, not load
concurrency. Idle CPU is effectively zero because both are event-driven servers that only
work when a client polls a queue or uploads a chunk.

Size of the images matters for node disk, not for RAM: 490 MB in containerd, once.

## 3. Sizing verdict against the live node

Node `athanor-node-01` was measured at **11860m CPU requests (98 %)** and **21896Mi memory
requests (78 %)** of a ~12100m / 28 Gi allocatable node. Request headroom is therefore
**~240m CPU** — the binding constraint, not memory.

| Resource | Request | Limit | Justification |
| --- | --- | --- | --- |
| CPU (per daemon) | 25m | 200m | Measured idle ≈ 0; 25m is scheduling weight, not need. Two daemons = 50m of the ~240m headroom. |
| Memory (per daemon) | 64Mi | 256Mi | Measured 28.7/29.6 MB RSS; 64Mi gives ~2× headroom over the measured peak, 256Mi absorbs a burst of queue backlog. |

Adding both pods moves CPU requests from 98 % to **~98.4 %** and memory requests by ~128Mi
(~0.5 pp). That is affordable **only because 25m is honest**: a 100m request per daemon
would consume 200m of the remaining 240m and put the next workload in `Pending`. The
observed failure mode on this node is exactly that (`FailedScheduling: Insufficient cpu`
while the node used 21 % of its CPU).

**Verdict: light on CPU and RAM.** This is one of the cheapest workload classes in the
cluster — comparable to a single small exporter, and an order of magnitude below
`forgejo`, `jellyfin` or `navidrome`.

## 4. Storage

| Volume | Class | Size | Why |
| --- | --- | --- | --- |
| `smp` state (`/etc/opt/simplex` + `/var/opt/simplex`) | `longhorn-strict-local` | 5Gi | Irreplaceable. Holds the CA certificate, the server certificate and the append-only **store log = every queue of every contact**. `docs/guides/storage-management.md:24` names this class for stateful single-node file state. |
| `xftp` state (`/etc/opt/simplex-xftp` + `/var/opt/simplex-xftp`) | `longhorn-distributed` | 5Gi | File chunks are transient by design (48 h retention, sender can delete). Losing them breaks in-flight transfers only, never history — the "re-generable" class, same verdict as `tiles`. Its CA lives on the same volume but is tiny and re-issuable from the exported key. |

Measured growth at rest is ~100 KB. The 5Gi is not about today's bytes: it is the quota for
message backlog on SMP (21-day expiry) and for chunks on XFTP (`-q 5gb` at init).

`ca.key` is **not** part of the wanted state: `init` writes it, the ceremony exports it to
the OpenBao host plane and deletes it from the volume. Treat the PVC as sensitive anyway —
the generated `smp-server.ini` contains the queue-creation password in clear text.

## 5. Maintenance workload

| Event | Frequency | Cost | Notes |
| --- | --- | --- | --- |
| `init` ceremony | **once per service, ever** | ~1 min each | Non-interactive: `init --ip <VIP> --password <secret> --disable-web -y`. A second `init` changes the fingerprint and strands every client: the initContainer guards on the presence of `smp-server.ini`. |
| Version bump | follow upstream release cadence | 1 PR | Image tag pinned; Renovate opens the branch, and per `renovate` skill the bump needs the L2/L3 check pair before arming. No schema migrations observed in `start --confirm-migrations` for a 7.x minor. |
| Server cert rotation | on compromise or expiry | ~5 min, needs the offline key | `smp-server cert` with `ca.key` restored temporarily. Until then the fingerprint is unchanged, so clients do not notice. |
| CA rotation | effectively never | full client re-onboarding | Not a routine operation. Requires re-adding the server on every device. |
| Log compaction | automatic | none | `start` compacts the store log and preserves the previous state file; verified on start. |
| Backup | per the Velero lane | small | Only the SMP volume is worth backing up (queues = the product). The XFTP volume is excluded by class. |
| Restore drill | once, then per storage change | minutes | Restore the log into a scratch pod, confirm queues reappear. |

Total steady-state attention: **zero recurring tasks**. There is no database to vacuum (the
log storage is the default; PostgreSQL is opt-in via `-d`), no cache to prune, no UI session
to rotate, no certificate renewal loop, no identity-plane registration.

## 6. Complexity

Low, and mostly *not* where people expect:

- **Not complexity:** no HTTP, no HTTPRoute, no Authelia/OIDC (ADR-119 excludes L4 lanes by
  design), no metrics endpoint, no ingress controller, no DNS record, no domain, no ACME.
- **Real complexity:** two one-way CAs whose fingerprints are client-held contracts; one
  custom L4 policy; one secret; and the init-once ordering. All of it is authoring-time
  complexity, not operating-time complexity.
- **The one genuinely sharp edge:** the generated `smp-server.ini` ships `port = 5223,443`
  and the XFTP ini ships `port = 443`. A pod running as non-root under PSS `restricted`
  cannot bind 443, so both inis must be rewritten to their pilot ports (`5223`, `8443`)
  before `start`. This is invisible in every "docker run" guide because those run as root.

Two further findings worth carrying into the guide, both measured:

1. **`--disable-web` is mandatory without a domain.** Without it, `start` generates a static
   site and then crashes the whole process with `no HTTPS credentials` / `HTTPS server
   crashed: ... web.crt: does not exist` — exit code 1, no useful retry. The relay dies for
   a feature nobody asked for.
2. **The printed server address embeds the queue password**: `smp://<fingerprint>:<password>@<host>`.
   Whoever holds that string can create queues on the relay. It is not a secret of the same
   class as `ca.key`, but it is a credential: never paste it into the repo, an issue, or a
   chat transcript.

## 7. Verdict

Light: ~58 MB RSS for the pair, ~0 idle CPU, 50m of the ~240m request headroom, 10 Gi of
claim against a mostly empty Longhorn plane, 490 MB of images. The maintenance surface is
one ceremony, one rotation procedure and one backup — with the sharp edges concentrated in
configuration (`--disable-web`, the 443 binds) rather than in operations.

If the pilot later grows a public frontend (the deferred escape hatch), the *network*
complexity changes, not the resource profile: the daemons stay this size.
