# TIL: `--dns` you can't see in resolv.conf can still be your DNS — and LB IPs can refuse bridges

**Date:** 2026-10-29 · **Track:** ci-fetch-race (follows ci-dns-blocky-ha)

## What happened

CI fetch died 15 consecutive attempts over two days with `Could not resolve
host: forgejo.athanor.local`. We fixed the host file (Quad9 out), restarted
CoreDNS and the runner, proved Blocky healthy (20/20 from the node) — and
fresh job containers still died. The host file was never the job path: the
runner's `container.options: --dns=192.168.100.242` bypasses it entirely.

## Surprise

Three compounding facts, all measured the same hour:

1. **The flag is invisible AND active.** Job `resolv.conf` shows only the
   aardvark gateway — `--dns` appears nowhere. But netavark hands it to
   aardvark as its upstream. A/B/C matrix, same minute, same Blocky: no-flag
   resolves (5 s), ClusterIP-flag resolves (0.3 s), `.242`-flag times out
   (20 s). A flag that doesn't appear in resolv.conf still decides DNS.
2. **The LB IP refuses bridges, the ClusterIP doesn't.** `.242` lives on
   eth0 as /32, so bridge packets hit host INPUT and miss the Cilium eBPF LB
   translation that node/pod packets get — connection refused, deterministically.
   Pod IP direct: answers. ClusterIP direct: answers. Same server, same second.
   Node digs succeed while jobs die, and the node is lying by succeeding.
3. **Restarts re-cool everything.** Helm upgrade + stakater-reloader bounced
   Blocky twice in 40 minutes mid-incident; every restart empties the cache
   and re-opens the exact window you're trying to close. Failure mode tells
   you the layer: fast NXDOMAIN = a poisoner answering (Quad9 era); slow
   timeout = nothing answering (bridge→LB path dead).

## Rule

- Test DNS from the exact source network namespace (a throwaway container on
  a fresh bridge), never from the node. For in-cluster consumers reachable
  from bridges, prefer ClusterIP over external LB IPs. And when a DNS flag
  doesn't show in resolv.conf, prove it's inert — don't assume it.

See also: `2026-10-28-quad9-nxdomain-poison-internal-zone.md` (the poison),
`2026-10-28-blocky-ha-for-ci-consumer.md` (the HA track), `odd/tasks/ci-fetch-race.md`
(full evidence chain L1–L17).
