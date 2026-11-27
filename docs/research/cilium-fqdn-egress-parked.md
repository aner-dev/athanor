# FQDN egress: parked with evidence — what was proven, what BPF lab would cost, and the proxy way out

Status: PARKED (operator decision 2026-11-25). Not abandoned: every claim below
was measured, and the re-entry conditions are explicit (§7). Supersedes nothing;
complements `postmortem-2026-11-15-datapath-handoff.md` (§8: the hand-off is
still the hole) and the live trackers `odd/tasks/fqdn-blackhole-probe.md`,
`odd/tasks/pilot-fqdn-redirect-repro.md` (merged — the lane's own log; its measurements
live in `odd/pilot-fqdn-redirect-repro/REPORT.md`), `odd/tasks/dns-handoff-guard.md`.

## 1. What was proven, piece by piece (prod, read-only unless noted)

| # | Statement | How it was proven |
|---|---|---|
| 1 | The FQDN cache never fills because the DNS proxy never receives | `cilium_policy_l7{proxy_type=fqdn,rule=received}=0` for weeks; `fqdn cache list` empty; canary exit 7 in ms |
| 2 | The redirect was never installed (until G2) | `bpf policy get <ep>` showed `PROXY PORT NONE` on 53/UDP+TCP with `rules.dns` on the `:443` lane; the redirect installs per the port-53 decision path, which lived in `ccnp-global-dns-egress` (no rules) |
| 3 | G1 (`ip rule prio 8 iif lo fwmark 0x200/0xf00 lookup main`, host) fixes the pod→proxy hand-off | K3D ×2 paths (native + tunnel): `received +6/+14`, cache filled with real IPs, curl 200, with revert-back-to-broken measured both ways; `IP_LOCAL_SOURCE` at `ip_rcv_finish_core` as the drop signature |
| 4 | G1 is live on athanor-node-01 + boot-persistent (`/etc/local.d/cilium-dns-handoff-guard.start`); gate clean (watchdog 6/6, no new Error pods, canary kept its known signature) | `ip rule show`, file verified, post-apply gate |
| 5 | G2 (`rules.dns` on a dedicated `:53` lane) installs the redirect in prod | `bpf policy get`: `53/UDP PROXY PORT 34933`; `received/forwarded` climb per query; CoreDNS logs the forwarded queries and answers them |
| 6 | The forward leaves the host (spoofed source = endpoint IP, mark `0x6c20b01`, `OUT=cilium_host`) | iptables LOG counters +4/+4 on OUTPUT+POSTROUTING; dmesg shows full tuple |
| 7 | CoreDNS receives AND answers | Correlated logs with the canary CronJob suspended: suffix-1 NXDOMAIN in 0.0001 s |
| 8 | The answer never reaches any observable consumer | Endpoint pod `InDatagrams=0` across queries; no proxy socket binds the spoofed IP:port (checked twice); zero UDP `kfree`; zero Cilium monitor drops in 3 windows; cache stays empty; proxy logs `i/o timeout` |
| 9 | G3 (ingress from kube-dns on the canary CNP) changed nothing | Canary still red post-merge with identical signature |
| 10 | The 0x200 family does NOT cover the forward leg (`0x6c20b01 & 0xf00 = 0xb01`) | `ip route get` with the live mark; G1 matches the input-validation lookup, nothing proves it matches the forward lookup |
| 11 | Table 52 on the node is the Tailscale tailnet (100.64/100.100); irrelevant to pod traffic | `ip route show table 52` |
| 12 | Host firewall (`ccnp-host-baseline-firewall`) is staged/inert, not enforcement | File header says so; never enabled |

Net: the chain works end-to-end **until CoreDNS answers**; the answer vanishes
between CoreDNS's sendmsg and every observer (pod netns, proxy socket, kfree,
monitor, conntrack-visible state). That is the entire remaining unknown, and it
is down to ONE hop.

## 2. Why the BPF lab is parked, not cancelled

What it would take to see the drop: per-packet tracing on the reply path with
task/flow correlation (tc mirrors or retprobes on the host datapath, or
CoreDNS-side socket instrumentation). That means:

- **Laboratorio con el nodo vivo, sin red.** Single node, single writer: a bad
  tc filter or a hung trace window degrades the only datapath there is. There
  is no second node to absorb production while experimenting, and no console
  beyond SSH (see `cybersecurity-host-operations.md`: no tocar host).
- **Bajo nivel, alta ambigüedad.** The candidates left (reply socket match vs
  endpoint delivery vs conntrack state vs BPF redirect on cilium_host) need
  kernel-version-specific reading (7.1.9-artix), not config changes. Each
  experiment is 1–2 h of careful live work for one bit of information, and the
  last 30+ live probes returned "silent everywhere" every time. Diminishing
  returns have set in.
- **No bloquea nada que no tenga bypass.** See §4: every blocked workload has
  a proxy-shaped exit that needs zero Cilium fixes.

Revisit triggers (any one reopens this): Cilium ships a fix touching the DNS
proxy reply path (watch the 1.20.x/1.21 changelogs); a second independent
observer (eBPF exporter, Hubble TCP retransmit counters) makes the reply
visible; or a workload appears that cannot use a forward proxy (raw UDP
upstream, non-HTTP(S) protocol with pinned certs that break under CONNECT —
none in the repo today).

## 3. Relevance: what is actually blocked vs what already works

Proven-broken (FQDN egress through Cilium, no workaround in path):

| Workload | Symptom | Evidence |
|---|---|---|
| `ddns-updater` (CronJob) | `urlopen ... Errno 113`, pods in Error loop | live jobs, task doc lane |
| `fqdn-egress-canary` | exit 7 / DNS leg, by design | live jobs |
| Prowlarr indexers | sync 000, `Host is unreachable` | obs 2026-11-14 (arr-stack) |
| Lidarr metadata import | 503 on `api.lidarr.audio:443` on import | obs 2026-11-14 |
| Beets (musicbrainz.org) | tagging dead | obs 2026-11-14 |
| Renovate registry fetches | `toFQDNs` lanes (has partial mitigations elsewhere, still FQDN-shaped) | `apps/renovate/base/networkpolicy.yaml` |

Working today (untouched by the defect):

| Plane | Why it survives |
|---|---|
| Torrent plane (gluetun + qBit) | own netns + own DNS, never touches the Cilium DNS proxy |
| LAN DNS (Blocky `.242`), cluster DNS for `*.svc` | L3/L4 lanes, no proxy involved |
| Ingress (Gateway VIPs, HAProxy `.245`, tunnels) | north-south, no egress proxy in path |
| Any egress pinned to IPs/CIDRs (`toCIDR`, `toEntities: world` on fixed ports) | no FQDN identity needed, no redirect installed |

## 4. Correction (2026-11-25, verified): gost EXISTS — media-only by doctrine

The first version of this section said no egress forward proxy exists. That
was wrong (stale checkout): three `gogost/gost:3.3.3` deployments are live
and Flux-managed — `media/gost` (`:8888` HTTP + `:1080` SOCKS5, no auth),
`miniflux/miniflux-gost` and `finance-hub/x402-gost` (HTTP-only). Manifests on
`forgejo/main` (this lane's checkout predates them; see
`docs/research/gost-egress-scope-decision.md`).

What does NOT exist is a proxy `ddns-updater` (or any non-media workload) can
use: `media/gost` ingress is pinned to `namespace: media`, and widening it is
explicitly rejected without a security ADR (`gost-egress-scope-decision.md`:
media-only verdict; "no cluster-wide proxy today, re-evaluate with a real
consumer outside `media`"). HAProxy stays ingress-L4, tunnels stay ingress,
gluetun stays a torrent netns. So: the blocked non-media workloads still have
NO bypass today — but the mold to build one exists and is proven.

## 5. Design: namespace-local gost replica (the way out, mold exists)

Principle: a forward proxy needs **only L4 rules end-to-end**, which never
engage the broken DNS proxy. Pod → proxy over ClusterIP (or DNS name —
cluster DNS works), proxy → world over `toEntities: world` :80/:443. The
proxy itself resolves via cluster DNS (healthy). No `toFQDNs`, no `rules.dns`,
no per-destination CNP churn ever again.

This is not greenfield: copy the `miniflux-gost` / `x402-gost` mold (same
image pin `3.3.3`, HTTP `:8888`, app-ANDed ingress peer, `NO_PROXY` for
cluster ranges — see `apps/miniflux/base/helm-release-gost.yaml` and
`cnp-gost.yaml`) into a `ddns-updater`-local replica. Do NOT point ddns at
`media/gost` (violates the media-only verdict; widening needs a security
ADR per `gost-egress-scope-decision.md`).

Recommended shape (pilot first, then per-workload rollout):

- **Vehicle**: `gost` (HTTP CONNECT + SOCKS5, one static binary, precedent in
  the repo's proxy-engine map obs 2026-11-22) in its own namespace, ClusterIP
  Service, no TLS interception (CONNECT passthrough preserves end-to-end TLS;
  nothing to mint, nothing to trust).
- **CNP shape**: proxy Deployment gets one egress lane (`toEntities: world`
  or explicit `toCIDR 0.0.0.0/0`, ports 443 + 80); each consumer gets one
  egress lane to the proxy's ClusterIP:port only. Consumers set
  `HTTP_PROXY`/`HTTPS_PROXY` (+ `NO_PROXY` for `.svc.cluster.local`,
  `.athanor.local`, pod/cilium CIDRs).
- **Pilot workload**: `ddns-updater` — Python honors proxy env vars, needs
  only `api.ipify.org` + `desec.io` over HTTPS, and its failing CronJob IS the
  gate (Error → Completed with a real IP update). Smallest blast radius with
  a built-in green signal.
- **Rollout order after green**: Prowlarr → Lidarr → Beets → Renovate (check current mitigations first), one
  lane each, each gated by its own probe. Never two workloads in one PR. Note: radarr/lidarr/beets/chaptarr/transcribe ALREADY consume `media/gost` (contract `tests/gost-v3-contract.sh:18-24`) — no action needed there.
- **Known caveats (pilot must prove, not assume)**: per-app proxy-env support
  (Python: yes; .NET HttpClient honors `http_proxy`/`https_proxy` — the arr
  stack needs one live proof each); no client cert pinning against CONNECT
  (none known); proxy DNS uses cluster DNS (fine); auth: start anonymous in a
  closed namespace, add `proxy-auth` via ESO only if the threat model demands
  it; observability: scrape gost's metrics + one VMRule on upstream failures
  (the proxy becomes the single egress chokepoint — alert it like one).
- **Out of scope**: public `*.athanor.fyi` exposure, VPS edge, anything that
  changes ingress. This lane is egress-only.

Acceptance for the whole program: `ddns-updater` Completed with a real
propagated IP + zero new `toFQDNs` lanes added anywhere while it lands.

## 6. Decisions recorded

- Upstream filing: **parked by operator** (Cilium ignores AI-written issues;
  no manual filing will happen). The bundle (REPORT-GUARD + raw + this doc)
  is file-ready if that ever changes.
- BPF reply-path lab: **parked** per §2 (revisit triggers listed there).
- G1/G2/G3 stay merged (inert without a working reply path, required with
  one; zero regressions measured). The canary stays red by design until §5 or
  a proxy fix lands — it is now a pure regression detector, which is its job.

## References

- `odd/tasks/dns-handoff-guard.md` L1–L4 (lane log, all measurements + reverts)
- `odd/pilot-fqdn-redirect-repro/REPORT.md` §3–§6 + `odd/dns-handoff-guard/REPORT-GUARD.md` §3–§7 (evidence)
- `postmortem-2026-11-15-datapath-handoff.md` §8, `cilium-issues-index.md` (Pending NOT FILED), ADR-122
- `scripts/cilium-proxy-return-rule.sh`, `scripts/cilium-dns-handoff-guard.sh` (host-plane precedent pattern)
- Proxy-engine map: Engram obs 2026-11-22 (`proxy-engine-map`); HAProxy: ADR-137/138
