# cilium-l2-vip-silence — ODD feature doc

Steady-state ARP silence on LB VIPs (.240–.244) from the node vantage.
Watchdog detection is proven (post-#201); the silence itself is unexplained.
Research-first slice: no fix is pre-decided.

## Specs

- S1 — Watchdog verdict (post-#201, node vantage), verbatim:
  `SILENT: 192.168.100.240 ... not answering ARP on eth0` (jobs
  `arp-watchdog-29888450/55/60` Failed). 5/5 VIPs SILENT with healthy agent.
- S2 — Cold-boot hypothesis REFUTED: reboot already done (up 31 min, boot
  ~17:31 vs #201 merge 17:28); leases re-announced (`cilium-l2announce-*`
  holder `athanor-node-01`), datapath OK (`curl -sk https://.240:443` → 404
  Envoy), yet ARP silence persists → steady-state, not lease race.
- S3 — `ip neigh` (node): VIPs without MAC (`.239 INCOMPLETE`, `.242 FAILED`,
  no `.241` entry). Phone via `.242` Blocky proves LAN datapath works →
  node-vantage suspect, laptop vantage decisive (outputs pending).
- S4 — Transport facts: SSH to `.241:2222` (forgejo) works from node (TCP OK);
  so the silence is ARP-specific, not L3-down.
- S5 — Non-goals: front-door `:443` 403 (upstream `cilium/cilium#49297`,
  tracked separately); phone path; docs lanes (all merged).

## Tasks

- [x] T1 — Laptop vantage verdict CLOSED (`.98/24`, 2026-10-30): `arping -c 3`
  5/5 ANSWER, unicast replies from single MAC `D8:43:AE:6E:7E:95` (3–14ms);
  `nslookup ... .242` OK (→ `.241`); `ssh -p 2222` L4 OK (`Permission denied
  (publickey)`, expected); `ping .240` 100% loss with `Redirect Host` +
  `Destination Host Unreachable` sourced from unknown `.239`. Owner: human.
  Refines the problem: ARP replies EXIST on the wire (external vantage hears
  them) while the node-local prober hears nothing; plus an L3 anomaly
  (`.239` redirect) and a MAC to identify (node eth0? Cilium? third actor?).
- [x] T2 — Bounded research (delegated-direct, read-only): live BPF/LB-IPAM
  state (`cilium-dbg` LB map, L2 announcement lease objects, agent
  `enable-l2-announcements`/devices config, kube-proxy-replacement mode) +
  upstream Cilium L2 requirements for single-node. Returns: ranked causes +
  evidence per S1–S4, no fix. Route trigger: mapping (4+ areas). —
  **DONE 2026-11-26** (see L11): the object-first branch superseded the BPF
  branch. No L2-announcement defect: lease
  `cilium-l2announce-simplex-smp` present throughout, pool
  `192.168.100.240-.254` healthy, `.246` owned by `simplex/smp`
  (`443,5223`), and the DARK window tracked a real relay outage.
- [x] T3 — Decide fix from T2 ranking (parent, one focused question max if a
  product/design decision is truly open; else decide inline). —
  **DECIDED 2026-11-26**: no change to the probe contract. The expectation is
  correct (`.246` is owned and its ports are discovered from the owning
  Service), so removing or special-casing it would manufacture a false green.
  Scope = record the ownership map where a reader looks first + kill the
  orphan-file abort bug.
- [x] T4+ — Implement per T3 (work units ≤ slice heuristic, verify by effect:
  node `arping` + laptop vantage; TDD n/a — datapath, mode source: session). —
  **DONE 2026-11-26** (L11): `scripts/arp-watchdog.sh` banner + ownership map
  + `((failed++))` abort fix; TIL
  `docs/til/2026-11-26-dark-vip-needs-a-second-probe.md`; deployed script
  untouched by design. Verify-by-effect = the deployed probe path re-run on
  `.246` (exit 0) plus the same-minute `probe_success` attribution.

## Log

- L1 — User (2026-10-30): `dale, convertilo en proximo slice y planea el ODD y/o research para fixearlo`
- L2 — Slice created from merged-lanes session; T1 awaits laptop outputs
  requested earlier (`arping`/`nslookup`/`ssh -p 2222`/`ping` + laptop net
  check). TDD disabled (verify by effect), delivery `ask-on-risk`, route
  delegated-direct (mapping trigger foreseen at T2).
- L3 — Doc relocated to slice branch `fix/cilium-l2-vip-silence` as first
  commit; execution continues in a fresh session (resume via `mem_context` →
  `mem_search` → task file).
- L4 — T1 partial (laptop `.98/24`, 2026-10-30): `nslookup ... .242` OK
  (→ `.241`); `ssh -p 2222` L4 OK (`Permission denied (publickey)`, expected);
  `ping .240` 100% loss with `Redirect Host (New nexthop: .240)` +
  `Destination Host Unreachable` sourced from unknown `.239`; `arping`
  produced NO data (zsh autocorrected to `_arping`, binary likely absent on
  Debian slim — retry pending). Read: not node-specific (laptop also fails
  L3 to `.240`) while `.242` serves L7 → per-VIP state divergence, input to T2.
- L6 — Correction to L5: `.239` IS the node itself (`eth0` =
  `192.168.100.239/24`, MAC `d8:43:ae:6e:7e:95` = the ARP reply source).
  The `.239 INCOMPLETE` entry was pod-netns vantage, not node-vantage.
  Standing hypothesis: host kernel answers VIP ARP (check `proxy_arp`),
  watchdog pod in separate netns is structurally deaf to host-MAC replies →
  SILENT is a measurement artifact. Laptop `ping .240` failure is consistent
  with LB VIPs having no ICMP backend (L4/L7 proven OK). T2 rebriefed:
  confirm mechanism (proxy_arp vs Cilium L2 responder), upstream-correct
  watchdog design (host-netns? TCP-health instead of ARP?).
- L7 — `proxy_arp` reads 0 on `eth0` and `all`: kernel is NOT the answerer.
  Answerer is almost certainly the Cilium agent L2 responder (replies carry
  the selected interface MAC — consistent with upstream behavior). Pod-netns
  deafness stands as the SILENT mechanism. Node `ip neigh` holds no VIP
  entries (pod-table `.239 INCOMPLETE` explained).
- L8 — T2 verdict reviewed; slice rebased onto `forgejo/main@87038d6a`
  (was stale at #195, missing #201/#204/#206). Corrections to worker output:
  (a) lease-5m claim REFUTED — no `leaseDuration` in our values (chart
  defaults commented 15s/5s), so Q4's tradeoff dissolves (single-node
  failover is moot anyway); (b) `.244` HAS a declarative owner now
  (`apps/headscale/base/service-plaintext.yaml`, landed via #204);
  (c) watchdog manifests ARE in-tree post-rebase (cronjob+script) and the
  cronjob ALREADY runs `hostNetwork: true` — so pod-netns deafness cannot
  explain SILENT. Refined mechanism: single-node self-probe blindness — the
  lease-holder's own ARP broadcast never re-enters eth0 ingress, so the BPF
  responder (which answers wire-arriving requests, proven by laptop 5/5)
  never hears it. T3 DECISION (evidence-determined, no user question): fix
  = TCP-health primary per VIP (node→VIP hairpin proven: `curl -sk
  https://.240` → 404), ARP demoted to informational-only; no lease changes;
  extend API discovery to fetch service ports per IP. T4 = single-file edit
  (`arp-watchdog.sh`) + verify by effect (manual probes from node, script
  `--no-discover` run, next CronJob green).
- L9 — T4 implemented + verified by effect (2026-10-30, node vantage):
  `bash -n` clean; full `--no-discover` run with per-VIP ports → EXIT=0,
  5/5 TCP live (old script: EXIT=1 SILENT); discovery jq run against the
  live API returns exact IP+ports (`.240 80,443` `.241 80,443,2222,9444`
  `.242 53,4000` `.243 2222` `.244 80`); bare-VIP (no ports) → EXIT=1
  fail-loud `no known service ports`, no silent green. CronJob-green on the
  next scheduled run is the post-merge observation (not blocking).
  Work unit: TCP-first watchdog commit on this branch (script + this doc).
- L10 — Pushed + PR #208 opened against `main` (No Conflicts; L2 render
  4/4, kubeconform 43/0/0). Merge on CI-green is the user's call;
  post-merge verification (CronJob green on next schedule, ESO-style
  Flux watch) runs after the merge event.
- L11 — T2/T3/T4 closed on `fix/arp-watchdog-dark-vip` (2026-11-26, bounded
  read-only cluster access, no cluster object mutated). Refined fact: the
  measured `DARK: 192.168.100.246 / RESULT: 1/8` came from jobs
  `29928450/60/70` (15:30, 15:40, 15:50Z); the last two runs
  (`29928805` 21:25Z, `29928810` 21:30Z) are **green**, `RESULT: all 8 VIP(s)
  serving TCP`. `kubectl` enumeration refutes (b): `.246` is
  `Service simplex/smp`, annotation `lbipam.cilium.io/ips: 192.168.100.246`,
  ports `443` and `5223` (both `targetPort 5223`), lease
  `cilium-l2announce-simplex-smp` present, and the deployed discovery jq
  returns exactly `192.168.100.246 443,5223`. `443` and `5223` both accept TCP
  right now. Ownership map today: `.240`/`.241` Gateway Services
  (80,443 / 80,443,2222,9444), `.242` blocky (53,4000), `.243` forgejo SSH
  (2222), `.244` headscale-plaintext (80), `.245` headscale-haproxy (443),
  `.246` simplex/smp (443,5223), `.247` simplex/xftp (8443). So the verdict is
  (a) as to ownership — nothing stale to remove — but the darkness was NOT a
  watchdog or Cilium datapath defect: a same-minute independent probe agrees
  (`probe_success{job="blackbox-simplex-smp"}` = 0 at 15:30/15:40/15:50 and 1 at
  15:35/15:45/15:55;
  `kube_endpoint_address_available{namespace="simplex",endpoint="smp"}` = 0 at
  15:30), i.e. the relay was flapping with no ready endpoint at the dark
  minutes and the watchdog was a TRUE POSITIVE on the backend lane,
  self-cleared by 15:55Z. Fix shipped (no probe
  contract change, good-path only): `scripts/arp-watchdog.sh` now carries a
  SUPERSEDED banner naming the file that actually runs, the measured VIP→owner
  map, and the note that `.246`'s DARK window was real; plus the
  `((failed++))` abort fixed — under `set -e` that arithmetic command returns 1
  while `failed` is 0, so the orphan aborted after the first dark VIP (observed
  before the fix: one `ALERT` line, no `RESULT` line; after: full sweep and
  `RESULT: N/M`). Tooling: host lacks `journalctl` (OpenRC) and deleted pods'
  logs, so attribution used vmsingle ClusterIP `10.43.227.145:8428` from the
  node. Deliberately NOT done: no edit to the deployed
  `infrastructure/.../cilium/base/arp-watchdog.sh` (a `.246` allowance would be
  a false green) and no cluster mutation (a pod restart was not needed and is
  not authorized). Open, reported to the parent rather than fixed outside this
  slice's surface: `ALERT_COOLDOWN` cannot persist across runs because the
  cooldown files live in a per-pod `emptyDir`, so every DARK run re-pushes for a
  VIP that is still dark (structural, from the CronJob + script; not counted),
  and `docs/guides/cilium-l2-watchdog.md` §4 still lists only six VIPs.
