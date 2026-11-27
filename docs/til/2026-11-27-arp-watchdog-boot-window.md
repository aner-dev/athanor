# A watchdog with no boot grace manufactures its own incident history — and `/proc/uptime` is the only boot-age probe a `list services` serviceAccount can afford

## Context

The Cilium L2 watchdog (`kube-system/arp-watchdog`, every 5 minutes) probes each
L2-announced VIP with TCP and exits 1 when one is dark, so a red Job *is* the
alert. The athanor node reboots daily through `safeoff` around 08:30 and takes
~6 minutes to come back — longer than the 5-minute schedule. Nothing was
listening on four of the eight VIPs for the first minutes, so **every reboot
manufactured red Jobs**, and with `failedJobsHistoryLimit: 3` those turned into
~20 hours of `Error` pods in `kubectl get pods -n kube-system`.

Measured 2026-11-27, from the CronJob log of a run inside the boot window:

```
DARK: 192.168.100.247 — no TCP service port answered
RESULT: 4/8 VIP(s) dark or unverifiable
```

Thirty seconds later the same CronJob reported `Complete 1/1`. The watchdog was
not broken; it was answering a question ("does the VIP serve?") during the only
minutes in which the honest answer is "not yet".

## Surprise

Two surprises, one per half of the fix.

**1. The verdict was correct and still useless.** Every other signal that could
have excused the window — leases, BPF frontends, agent health — was green, which
is exactly why the synthetic probe exists (`docs/til/2026-10-29-cilium-l2-announcer-silent-after-reboot.md`).
A synthetic probe cannot be softened into "probably fine"; the only honest
instrument is time. So the fix is a **time bound on the verdict**, not a weaker
probe: past the window every line and exit code is unchanged, including the
`ALERT:` push.

**2. Every "proper" boot-age signal was denied by the RBAC the pod already has.**
The serviceAccount `arp-watchdog` holds exactly `list services` and
`list gateways` (ADR-120 resource floor). The candidates and why each failed:

| candidate | verdict |
|---|---|
| node Ready `lastTransitionTime` | needs `get nodes` — denied. Also weak: a Ready flap **without** a reboot reads as young. |
| start time of coredns / cilium-agent | needs `list pods` — denied. Also measures cluster age, not node age. |
| anything already read | Services and Gateways carry no boot-time field; `metadata.creationTimestamp` survives reboots. |
| **`/proc/uptime`** | **readable, zero RBAC, zero API call** — first field is seconds since boot. |

`/proc/uptime` works because **uptime is not namespaced**: a container (this pod
is `hostNetwork`, but that is not even required here) reads the *node's* kernel
boot age. Kubernetes does not use time namespaces, so the value is the host's.
Tradeoff, recorded in the script: it is a Linux `/proc` detail rather than a
declared Kubernetes signal, and it measures the **kernel's** age, not the
cluster's maturity — but unlike the Ready condition it cannot be fooled by a
flap, because a flap does not reset a monotonic boot clock.

The failure mode is the load-bearing part: **if the probe cannot be read, there
is no grace.** The run warns
(`WARN: cannot read node boot age from /proc/uptime`) and falls through to the
normal sweep. A guard that cannot measure must never buy silence with its
ignorance.

Also worth naming: the grace had to be applied **before discovery**, not before
the probe. During a boot the API is usually not answering either, and a failed
discovery is `exit 2` — a second red Job for the same reboot.

The grace value is 900s because the datapath VMRule already solved this problem
with `time() - max(node_boot_time_seconds) < 900`, calibrated at 2.5x the
measured 6-minute healthy boot path
(`infrastructure/controllers/extended/observability/victoriametrics/base/observability/rules/datapath-container-health-rule.yaml`).
Two suppressions on the same node must not drift apart, so it is the same number,
declared as `BOOT_GRACE` in the CronJob rather than hidden in the script.

## What to do next time

- **Any alerting loop that fires faster than the recovery path manufactures its
  own history.** Before adding a 5-minute job, ask what its "young but healthy"
  state looks like; if the answer is "indistinguishable from broken", a boot
  grace (or a start-up probe) belongs in the first cut, not in the third
  incident.
- **`failedJobsHistoryLimit` is part of the alert design, not a cosmetic knob.**
  At a 5-minute schedule, `3` retained failures means ~20 hours of `Error` pods
  for one incident. One is enough to debug the last one.
- **Boot age from inside a pod, cheapest first: `/proc/uptime`.** No RBAC, no
  API, no extra object. Reach for node conditions only if you need "the node's
  Ready condition is young" *and* your serviceAccount can `get nodes` — and
  remember a Ready flap reads the same as a reboot.
- **Point the probe at a `PROC_ROOT` override so the test is offline.** The house
  idiom (`scripts/check-gateway-martians.sh`) let
  `tests/scripts/test-arp-watchdog-boot-grace.sh` prove both directions — young
  node exits 0 with a `GRACE:` line and no `DARK:`, old node with a dark VIP
  still exits 1 with `DARK:` + `ALERT:` + `RESULT: 1/8` — plus the probe-failure
  fall-through, with no cluster and no socket.

Related: `docs/til/2026-11-26-restarts-total-counts-boots-not-restarts.md` (the
same reboot, read through a counter instead of a clock),
`docs/til/2026-11-26-slow-restart-loops-evade-15m-alerts.md` (the opposite
failure: a grace that is too generous),
`docs/guides/cilium-l2-watchdog.md` §3 bis (the operator-facing contract).
