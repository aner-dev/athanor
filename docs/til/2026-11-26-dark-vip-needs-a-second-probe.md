# A DARK VIP is not a watchdog bug until a second, independent probe agrees

## Context

CronJob `kube-system/arp-watchdog` (every 5 min) went red three runs in a row
(`29928450/60/70`, 15:30/15:40/15:50Z on 2026-11-26) with exactly one line of
substance:

```
DARK: 192.168.100.246 — no TCP service port answered
RESULT: 1/8 VIP(s) dark or unverifiable
```

The other seven VIPs (`.240-.245`, `.247`) answered their service ports in the
same runs. The natural reading — the watchdog's VIP table asserts an address
nothing owns, so the *expectation* is the defect — was wrong, and the file that
looked like the VIP table (`scripts/arp-watchdog.sh`, four hardcoded ARP-only
VIPs) is not the code that runs at all.

## Surprise

Three separate traps, all invisible from the failing log line:

1. **The verdict comes from a file most people do not find first.** The script
   that runs is
   `infrastructure/controllers/core/networking/cilium/base/arp-watchdog.sh`,
   generated into ConfigMap `arp-watchdog-script` by `configMapGenerator`
   (`disableNameSuffixHash: true`) and mounted into the CronJob.
   `scripts/arp-watchdog.sh` is a superseded standalone copy; editing it changes
   nothing observable. `docs/guides/cilium-l2-watchdog.md` §3 already said so —
   the guide, not the manifest, was the cheaper first read.
2. **`.246` has an owner and it was genuinely down.** It is
   `simplex/smp` (`lbipam.cilium.io/ips: 192.168.100.246`, ports `443` and
   `5223`, both `targetPort: 5223`), discovered by the watchdog as
   `192.168.100.246 443,5223`. The lease `cilium-l2announce-simplex-smp` was
   present the whole time, so this was never an announcement problem. A second,
   independent probe of the *same minutes* settled it:

   ```bash
   curl -sG http://10.43.227.145:8428/api/v1/query \
     --data-urlencode 'query=probe_success{job="blackbox-simplex-smp"}' \
     --data-urlencode 'time=2026-11-26T15:30:00Z'        # -> 0
   curl -sG http://10.43.227.145:8428/api/v1/query \
     --data-urlencode 'query=kube_endpoint_address_available{namespace="simplex",endpoint="smp"}' \
     --data-urlencode 'time=2026-11-26T15:30:00Z'        # -> 0 (no ready backend)
   ```

   `probe_success` was 0 at 15:30, 15:40 and 15:50 — the three minutes the Jobs
   failed — and 1 at 15:35, 15:45 and 15:55. The VIP was dark because the relay
   had no ready endpoint, i.e. a true positive on the backend lane; the
   watchdog's own guide §5 ("three reds in a row = LB/backend lane, not
   announcement") pointed straight at it. Service endpoints were available again
   by 15:45 and every run since 15:55Z is green.
3. **Two real bugs live in the copy nobody reads.** `scripts/arp-watchdog.sh`
   aborted after the first dark VIP: `((failed++))` is an arithmetic command, so
   while `failed` is 0 it returns exit status 1 and `set -e` killed `main` — one
   `ALERT` line, no `RESULT` line, three VIPs never probed. And in the deployed
   script `ALERT_COOLDOWN` cannot work across runs: the cooldown files live in
   the CronJob's per-pod `emptyDir`, so every run starts with an empty cooldown
   directory and re-pushes for a VIP that is still dark (structural, from the
   manifest + script; not counted). The guide's "re-push solo vencido el
   cooldown" claims the opposite of what the state does.

## What to do next time

- Before "fixing" a watchdog verdict, identify the file that runs: for
  `arp-watchdog` that is the copy next to its CronJob, never `scripts/`.
- Attribute a DARK line with a *second* probe at the same minute, not a later
  one. vmsingle answers ClusterIP `10.43.227.145:8428` from the node host, so
  `probe_success` and `kube_endpoint_address_available` are queryable without a
  port-forward or an exec (OpenRC host: no journalctl, and pod logs of a deleted
  pod are gone).
- A DARK verdict on a VIP whose endpoints are `0` is the watchdog working. The
  fix, if any, is in the workload's rollout (here `strategy: Recreate`, one
  replica, local storage — every upgrade is a real dark window), not in the
  probe contract.
