# Operating the host-plane pre-mangle guard

The guard keeps one iptables rule first in `CILIUM_PRE_mangle`:

```
-A CILIUM_PRE_mangle -m mark --mark 0xf00/0xf00 -j RETURN
```

The Cilium agent rebuilds that chain on every restart, image bump or rollout, and
the rule is lost when it does. Without it, the transparent-socket-marked reply
packets never return and **every Gateway upstream 503s**. This is the workaround
for `cilium/cilium#49784`; the class and the retirement condition live in
[ADR-110](../adr/110-host-level-datapath-state-outside-gitops.md) (instance 2,
amendments 2026-11-06 and 2026-11-16). It is host-plane state **on purpose**: a
guard running inside the reconciliation would compete with the agent that deletes
it.

The guard is not decorative insurance. Measured 2026-11-16: **236 repairs in nine
days**, roughly one per hour. Treat it as a runtime dependency.

## Inventory

| Artifact (host) | Source of truth (repo) | Notes |
| --- | --- | --- |
| `/etc/cron.d/cilium-pre-mangle-guard` | `scripts/cron/cilium-pre-mangle-guard.cron` | `* * * * *`, invokes the script through the narrow `doas` exception |
| `/usr/local/sbin/cilium-pre-mangle-guard` | `scripts/cilium-pre-mangle-guard.sh` | installed copy must match by `sha256sum` |
| `/var/lib/cilium-pre-mangle-guard/` | — | state: `last-outcome`, `repaired-total`, `textfile/metrics.prom` |
| `/etc/cilium-pre-mangle-guard.env` | — | `NTFY_URL`, `root:root 0600`; `doas` strips the environment, so it cannot ride in on the crontab |

The metrics artifact is published from the state dir into `textfile/` (its own
subdirectory) and collected by node-exporter with
`--collector.textfile.directory=/host/root/var/lib/cilium-pre-mangle-guard/textfile`.
See [scrape-contract §6](../conventions/scrape-contract.md) for why the
subdirectory is not cosmetic.

## Install or upgrade

Three steps. Step 3 needs root, so it is the only privileged one.

```sh
# 1. the doas exception, appended LAST in /etc/doas.conf (last match wins):
#      permit nopass aner cmd /usr/local/sbin/cilium-pre-mangle-guard

# 2. the crontab file WITHOUT the .cron suffix (cronie skips dotted names):
doas install -m 644 scripts/cron/cilium-pre-mangle-guard.cron \
  /etc/cron.d/cilium-pre-mangle-guard

# 3. the script, then the state dir once:
doas install -m 755 -o root -g root scripts/cilium-pre-mangle-guard.sh \
  /usr/local/sbin/cilium-pre-mangle-guard
doas install -d -o aner -g aner -m 0755 /var/lib/cilium-pre-mangle-guard
```

Verify the copy is the one you meant to install — an out-of-date binary is the
failure mode this line exists for:

```sh
sha256sum scripts/cilium-pre-mangle-guard.sh /usr/local/sbin/cilium-pre-mangle-guard
```

## Verify by effect

Never verify by "the file is there". Four measurements, cheapest first:

```sh
# 1. the script's own verdict (exit 0 = present and first)
doas -n /usr/local/sbin/cilium-pre-mangle-guard status

# 2. it ran in the last minute, and the artifact is fresh
cat /var/lib/cilium-pre-mangle-guard/metrics.prom
tail -3 ~/.local/state/cilium-pre-mangle-guard.log

# 3. the series reached VictoriaMetrics
curl -sk -G https://vmui.athanor.local/api/v1/query \
  --data-urlencode 'query=cilium_pre_mangle_guard_in_place'   # expect 1
curl -sk -G https://vmui.athanor.local/api/v1/query \
  --data-urlencode 'query=time()-cilium_pre_mangle_guard_last_run_timestamp_seconds'  # expect < 120

# 4. nothing is firing
curl -sk -G https://vmui.athanor.local/api/v1/query \
  --data-urlencode 'query=ALERTS{alertname=~"CiliumPreMangle.*"}'
```

`in_place` is exported as a number because `0` has to be a measurement:
`UNREADABLE` is never reported as health.

## What each alert means, and the first action

| Alert | Meaning | First action |
| --- | --- | --- |
| `CiliumPreMangleGuardStopped` | no completed run in 5 minutes; the Gateway is unprotected and nothing is repairing it | `rc-service cronie status`, then run `status` by hand; the log's last lines say whether cron or the script died |
| `CiliumPreMangleChainUnprotected` | it ran and reported the chain missing or unreadable | `cilium-pre-mangle-guard converge`; if it exits 21 with `cannot read`, the `doas` exception or the binary is wrong, not the chain |
| `CiliumPreMangleGuardChurn` | more than 10 repairs/hour against a ~1/hour baseline | look at **Cilium agent restarts**, not at the guard. The guard is keeping up; that is why this is a warning |
| `CiliumPreMangleGuardSeriesMissing` | no series at all | the export path, not the guard: check `textfile/`, the node-exporter flag, and whether the installed script still writes it. While this is true, staleness **cannot** be detected |

## Rollback

```sh
doas /usr/local/sbin/cilium-pre-mangle-guard remove   # drops every copy of the rule
doas rm /etc/cron.d/cilium-pre-mangle-guard           # stops the convergence
```

Removing the cron without removing the rule leaves a rule that survives until the
agent next rebuilds the chain; removing the rule without removing the cron leaves
a cron that reinstates it within a minute. Do both, in that order, and expect the
Gateway to degrade at the next agent restart — which is the entire reason the
guard exists.

## Known failure modes

- **A refused read is not an absence.** Exit 20 says the chain does not exist;
  exit 21 says we could not look. Never collapse them: the incident this guard
  comes from was invisible precisely because silence was read as health.
- **The textfile directory is a shared namespace.** A foreign `.prom` declaring
  the same metric name with a different or missing `# HELP` makes client_golang
  reject the **whole gather**: every series disappears while the endpoint answers
  200. This is why the artifact lives in `textfile/`, and why
  `CiliumPreMangleGuardSeriesMissing` exists at all.
- **`doas` strips the environment.** `NTFY_URL` comes from
  `/etc/cilium-pre-mangle-guard.env`. Exporting it in the crontab silently does
  nothing.
- **Timestamps lie across time zones.** Pods report UTC, this host is `-03:00`.
  A state file that "has not been touched in three hours" may be three seconds
  old. Compare against `date -Is`, not against what a pod printed.
- **Notification is transition-based.** It fires when a run *enters* a non-ok
  outcome, never per minute. A silent repair is the evidence that the upstream
  bug is still live, so do not "fix" the noise by muting it.

## Retirement

Remove the guard, the cron line, this runbook and the ADR amendment when a Cilium
version stops clobbering the mark (the `IP_TRANSPARENT` reproduction leaves
`in_martian_src` flat), or when Cilium drops iptables — `converge` then exits 20
on every run and says so.

## Related

- [ADR-110](../adr/110-host-level-datapath-state-outside-gitops.md) — the class,
  the persistence form, and the alerting contract.
- [scrape-contract §6](../conventions/scrape-contract.md) — host-plane producers.
- [testing-and-validation](../guides/testing-and-validation.md) — how to prove a
  rule actually fires.
- `docs/til/2026-11-16-a-fix-that-repairs-hourly-is-a-dependency.md` — why the
  counter is the alarm you already own.
- `docs/til/2026-11-16-textfile-dir-is-a-shared-namespace.md` — the gather blast
  radius.
- `odd/tasks/host-plane-guard-observability.md` — the work that built this.
