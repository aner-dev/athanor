# Gateway L7 issues — state (2026-11-11)

Living index of every Gateway/Cilium L7 arc of the last weeks. Each arc keeps its own doc; this file only tracks **state + open items**. Rule: new evidence goes to the arc's doc, and this file gets a one-line update.

## Arc 1 — 403 `Access denied` from Envoy (October, closed)

All `*.athanor.local` HTTPS routes returned `403 Access denied (server: envoy)` while direct-to-pod stayed 200. Root cause proven live with `cilium monitor -t l7` (exact upstream signature); fix landed via the CEC ingestion lane.
Trackers: `odd/tasks/fix-gateway-403.md`, `odd/tasks/fix-gateway-403-cec-ingestion.md`, `odd/tasks/cilium-gateway-upstream.md` (early research).

## Arc 2 — Envoy→pod upstream stall, 503/5.0s (11-02 → 11-07, closed)

Every Gateway HTTPS route returned `503 upstream connect ... connection timeout` at exactly 5.0s (`cx_connect_fail` growing, `rq_success 0`, EDS healthy). Two distinct root causes with the identical symptom, four days apart: (a) egress-proxy fwmark `0x80b00` reply misrouted via table 2005 (no IPsec/WireGuard route) — fixed with `ip rule prio 9 fwmark 0x0a00/0xfff000 lookup local` persisted in `/etc/local.d/`; (b) mangle `-m socket --transparent` matching the *connecting* transparent socket after the first reboot (mark clobber). North-south verified green after the 11-07 cold boot and stable since.
Trackers: `docs/research/postmortem-2026-11-04-gateway-proxy-return.md`, `docs/research/postmortem-2026-11-06-gateway-mark-clobber.md`, `docs/research/gateway-envoy-postmortem.md`, `docs/research/cilium-envoy-human-guide.md` (drills), upstream `cilium/cilium#49784` (ours, Envoy→pod direction) + `#49872` (mark-clobber PR, open).

## Arc 3 — pod→Gateway L7 hairpin (11-07 → 11-10, open, upstream-paced)

Opposite direction, opposite cause, deceptively similar no-trace signature: pod-originated traffic to Gateway L7 listeners times out; the L7 backend is `127.0.0.1:<proxy-port>` (decoded Envoy proxy port), reachable via redirect/TPROXY from host netns but never from pod netns. Visible victims: Forgejo runner `ls-remote` per job, `ImageRepository` scans (`dial 192.168.100.241:443 i/o timeout` since 11-02) wedging `layer-05-apps`. Falsified along the way: H1/hostLegacyRouting, `bpf-lb-sock`, version regression (1.20.1–1.20.3 all fail incl. clean k3d), client-side registry fixes, app exclusion from layer-05, Envoy/agent restarts. Mitigations landed: LANE-C (CI via literal ClusterIP, green), PR #360 (`wait:false` temporal on layer-05).
Trackers: `odd/tasks/gateway-envoy-repair.md` (L31–L48), `docs/research/postmortem-2026-11-10-gateway-pod-to-vip-hairpin.md` (synthesis), `docs/research/cilium-gateway-l7-upstream-issue.draft.md` (fulfilled), upstream **`cilium/cilium#49962`** (OPEN, posted 11-11 as `aner-dev`).

## Doctrines that came out of the arcs

- East-west goes via ClusterIP; the Gateway edge is north-south only (`docs/til/2026-11-07-east-west-clusterip-gateway-is-north-south-only.md`).
- `check-ci-fetch-route.sh` watcher guards the LANE-C pin and the scan stall.
- No-trace timeout cheat sheet: `127.0.0.1:* (active)` L7 backend + pod-timeout/host-OK = Arc 3; deterministic 5.0s 503 north-south = Arc 2; drop silence + `upstream_cx_total 0` = attempt never reached Envoy.

## Open items

| # | Item | Owner | State |
|---|---|---|---|
| 1 | `cilium/cilium#49962` maintainer response → defines the next explore | human posts follow-ups; watcher (proposed) alerts | waiting |
| 2 | Revert PR #360 (`wait:false` → `wait:true`) together with the genuine gateway fix | human (merge decision) | pending, do NOT revert early |
| 3 | C1a agent credential scope verification for future upstream posts | agent lane (needs OpenBao session + `github-credentials-runbook.md` probe; C1a path failed 11-11, human C1 used instead) | pending |
| 4 | `:9444` second-layer characterization (pod→real-pod-backend also fails) | optional, read-only probes | open, curiosity only |
