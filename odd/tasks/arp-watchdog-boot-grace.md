# ARP watchdog boot grace

Suppress the `DARK` verdict while the node is inside its boot window, so a reboot
stops manufacturing red CronJob runs and a day of `Error` pods in `kubectl get pods`.

## Specs

**S1 — no DARK verdict inside the boot window.** The watchdog must not alert while
the node is still coming up. Verbatim from the request:

> "El watchdog **no tiene gracia de arranque**. Corre cada 5 minutes, el arranque
> tarda ~6, así que **cada reboot garantiza 1-3 jobs rojos** y después te quedan
> 20 horas de pods `Error` ensuciando `kgp`."

Measured justification (2026-11-27, node booted ~36 min before the reading):

```
DARK: 192.168.100.247 — no TCP service port answered
RESULT: 4/8 VIP(s) dark or unverifiable
```

Four of eight VIPs read "dark" during the boot because nothing was listening yet.
Thirty seconds later the same CronJob reported `Complete 1/1`.

**S2 — the boot grace must not weaken a real verdict.** A VIP that is genuinely
dark **outside** the window still exits 1 and still prints `DARK: <vip> — no TCP
service port answered` plus the `ALERT:` line. The grace is a time bound, never a
suppression of the probe.

**S3 — the run inside the window exits 0 and says why.** The job must show
`Completed`, not `Error`, and print an explicit line naming the boot grace and its
remaining seconds. Silence is not evidence.

**S4 — history noise goes down.** `failedJobsHistoryLimit: 3` keeps ~20 hours of
`Error` pods for a watchdog that runs every 5 minutes. Enough to debug the last
failure, not enough to pollute `kubectl get pods -n kube-system`.

**S5 — the change lands in the file that runs.** The CronJob mounts
`infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh` via
`configMapGenerator`. `scripts/arp-watchdog.sh` is a superseded orphan (documented
in its own header); editing it changes nothing observable.

## Tasks

- [x] T1 — Boot-grace guard in `arp-watchdog.sh` (S1, S2, S3, S5)
- [x] T2 — Offline test proving both directions: inside the window exits 0 with the grace line, outside it with a dark VIP still exits 1 and prints `DARK:` (S1, S2, S3)
- [x] T3 — `failedJobsHistoryLimit` reduced in the CronJob, and the guide plus a TIL updated (S4)

## Log

- **L1** — user request, verbatim: "dale, ejecutá ese fix del wtachdog y documentá"
- **L2** — context: found while reading `kgp -n kube-system` after the 2026-11-27
  09:00 boot. The three `Error` pods from 20 h earlier are history, not faults; the
  36-minute-old failure coincided minute-for-minute with the boot and the newest run
  was `Complete 1/1`. The watchdog itself is healthy — what is wrong is that it has
  no boot grace, so every reboot manufactures red jobs.
- **L3** — boot-age probe chosen: `/proc/uptime` (first field = seconds since boot).
  It is the only probe the existing RBAC allows — `get nodes` (Ready
  `lastTransitionTime`) and `list pods` (system-pod start time) are denied to a
  serviceAccount holding only `list services`/`list gateways` — and uptime is not
  namespaced, so the pod reads the node's real boot age with no API call. Tradeoff:
  a Linux `/proc` detail, not a declared Kubernetes signal, and it measures the
  kernel's age, not the cluster's maturity. Advantage over the Ready condition: a
  flap without a reboot cannot look young. Grace applied BEFORE discovery (a failed
  discovery during boot is itself `exit 2`, a second red job); probe failure WARNS
  and falls through to the normal sweep (`PROC_ROOT` override is the test seam, the
  house idiom of `scripts/check-gateway-martians.sh`). `BOOT_GRACE=900` reuses the
  datapath VMRule's `time() - max(node_boot_time_seconds) < 900` calibration and is
  declared in the CronJob env so the two cannot drift. Evidence: RED before the fix
  (`bash tests/scripts/test-arp-watchdog-boot-grace.sh` → 8 passed, 8 failed, exit 1,
  the young-node direction probing and printing `DARK:`/`ALERT:`), GREEN after (16
  passed, 0 failed, exit 0).
