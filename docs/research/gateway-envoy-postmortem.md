# Postmortem — Gateway Envoy→pod upstream stall (2026-11-02 → 2026-11-04)

Incident: every Gateway API HTTPS route (`:443`) returns `503 upstream connect error ...
connection timeout` at exactly 5.0s, while the TCP bypass (`:9444`) and all
direct-to-pod paths stay green. Single node, k3s, Cilium 1.20.3 → 1.20.4,
kernel 7.1.9-artix.

Canonical trackers (read these, this doc synthesizes):

- `odd/tasks/gateway-envoy-repair.md` L1–L30 — Lane A diagnosis + fix (this worktree).
- `odd/tasks/cilium-update.md` L1–L11 — Lane B upgrade (parallel lane, merged).
- `docs/research/cilium-envoy-human-guide.md` — mechanism deep-dive + recall drills.
- `docs/til/2026-11-02-cilium-l7-proxy-outage.md` — sibling CNP-leg view of the same outage.
- Upstream: `cilium/cilium#49784` (ours, open), `#35559` + `#30510` + `#32592`
  (same-signature precedents), `cilium-cli#3333` (JUnit XML bug found en passant).

## 1. Signature (the one paragraph to memorize)

EDS healthy + `cx_connect_fail` growing + `rq_success 0` + **deterministic 5.0s**
timeout ⇒ look BELOW L7/xDS, at the Envoy-upstream socket/reply path. The SYN
leaves Envoy, the pod answers (proven at every layer), the SYN-ACK reaches the
host stack — and the TPROXY socket never completes. Everything verifiable from
outside is green; the fault lives in the ~1-meter stretch between stack and
socket (reply-path demux by mark/socket).

## 2. Timeline

| When | Event | Evidence |
| ---- | ----- | -------- |
| ≤ 11-02 14:09 | Gateway serves (Grafana recovered by an earlier reboot) | precedent in L15–L16 |
| 11-02 14:09 | Break onset coincides with new Envoy process (no config change anywhere near; last HelmRelease change 10-29) | `started 14:09:05Z`, `init_fetch_timeout` at birth |
| 11-02 eve | Triaged: runner dead, registry scans dead (token-realm detour), `layer-05-apps` stalled; ClusterIP workarounds restore polling (PR #286) | L1–L4, L19–L21 |
| 11-03 | Lane B: 1.20.3→1.20.4 (ships #49568/#49383 + CVE fix), k3d gates green, PR #288, merged, live | `cilium-update.md` L1–L10 |
| 11-03 | Lane A: config_dump diff `:443` vs `:9444` ⇒ **identical** (verdict b) | L25 |
| 11-03 | Single map generation + single pin set confirmed (stale-generation theory dead) | L27 |
| 11-04 | **Reboot-juez: still 503** ⇒ code, not state (5 state resets exhausted) | L28 |
| 11-04 | Minimal repro: fresh `http-echo` + HTTPRoute on `:80` ⇒ same 503/5s ⇒ **generic leg failure** | L29 |
| 11-04 | Upstream follow-up posted (`#49784`, comment `6615917339`) | L29 |
| 11-04 | Knob hunt ⇒ H1 `bpf.hostLegacyRouting: true` (PR #290, open, mergeable) | L30 |

## 3. Hypothesis ladder (how each died — this is the learning)

1. **H-CT (stale conntrack)** — died L2/L3: fresh curls create fresh CT entries
   traversing BPF in both directions; total flush would be cluster-wide pain for
   zero expected gain.
2. **H-Envoy-state** — died L15/L16: recreate ×2, no change (second recreate even
   worsened Grafana once — precedent against blind restarts).
3. **H-agent-state** — died L8: agent restart rebuilds TC/BPF/xDS, same symptom,
   zero drops in monitor (reply doesn't die *with verdict*, it never arrives).
4. **H-generations (stale pinned maps / detached progs shadowing live ones)** —
   died L13–L15, buried L27: two generations coexisted pre-restart, but the old
   was detached/inert; post-upgrade only one generation exists at all.
5. **H-routing** — died L6/L7: `ip route get … from …` without `iif` LIES (F4);
   with `iif cilium_host` both directions resolve; `local 10.42.61.59` present.
6. **H-version** — died L26+L28: 1.20.4 (with #49568/#49383) changes nothing;
   k3d bisection already showed 1.20.2 fails identically.
7. **H-state (all of it)** — died L28: node reboot changes nothing.
8. **H-config-per-cluster** — died L25: normalized cluster diff IDENTICAL.
9. **H-app/TLS/port-specific** — died L29: fresh echo backend, plain HTTP `:80`,
   other namespace ⇒ same signature. **Generic leg failure, proven.**
10. **H-BPF-host-routing (SURVIVOR)** — BPF host routing (`hostLegacyRouting:
    false`) bypasses the netfilter host stack that owns the mark-based reply
    machinery (mangle rules + policy tables verified sane but possibly
    unconsulted). Exact-signature precedents #35559/#30510 prescribe
    `hostLegacyRouting: true`. Fix attempt: PR #290.

## 4. Mechanism (teach, don't repeat — details in the human-guide §§4–7)

```
client → :443 → TPROXY redirect → Envoy (hostNetwork, mark 0x200/0x800)
  → upstream SYN (src 10.42.61.59) → veth → pod (replies fine)
  → SYN-ACK → host stack (seen) → ??? → TPROXY socket (never)
```

- Kubelet probes (same src IP, host netns, **mark 0**) complete in <1ms over the
  same veth. The only systematic difference is the flow's mark/identity.
- With `hostLegacyRouting: false`, BPF does host routing and bypasses netfilter;
  the reply must be demultiplexed to a transparent socket by mark/socket lookup
  in a path that no longer consults the (healthy) policy-routing tables.
- `:9444` TCPRoutes never touch Envoy (datapath eBPF passthrough) — that's why
  "same Envoy serves :9444 fine" was imprecise: same *node* serves TCP fine while
  *all* Envoy HTTP upstreams fail identically.

## 5. Why the obvious fixes were wrong (and what was right)

- Restarting Envoy/agent re-registers live state; the fault was never in live
  state (5 resets prove it). Blind restarts cost Gateway flaps and once made
  things worse.
- Upgrading was hygiene (CVE-2026-111943), not cure: bisection + version-stable
  config + post-upgrade identity already predicted it; L26 called it before T5.
- ClusterIP workarounds (PR #286) restored polling but **not** scans — the token
  `realm` detours through the dead gateway (L24). Behavior invisible to L2/L3,
  only visible post-merge: a standing lesson about validating *through the real
  path*, not the bypass.
- The highest-value artifacts were all *negative with teeth*: verdict-b diff,
  reboot-juez, generic repro. Each closed a door permanently instead of
  narrowing a corridor.

## 6. Open threads (as of PR #290)

- Does `hostLegacyRouting: true` clear S1? (test immediately post-reconcile; H2
  = BandwidthManager/BBR on pod sockets if not.)
- Maintainer replies on #49784 (bundle posted; minimal-repro evidence held for
  the follow-up comment).
- Why 14:09 on 11-02 with no config change? Forensics open (Envoy restart
  trigger unidentified; kernel 7.1.9 recency noted but unproven).
- `envoy-repro` namespace alive until ordered deleted; runner job-containers
  still can't pull `registry.athanor.local` (gateway-dependent).
- C1a agent credential missing (OpenBao path down) — agent published upstream
  as human C1 under explicit order; restore the narrow credential.

## 7. Lessons to keep

- **Signature first, mechanism second, knob last.** The 5.0s determinism + healthy
  EDS combo pointed below xDS on day one; every state reset after that was
  confirmation spend, not search.
- **A diff that returns IDENTICAL is evidence**, not a failed experiment
  (verdict-b raised Lane B priority and killed the config hunt in one move).
- **Reproduce in generic before theorizing in specific.** The echo+HTTPRoute
  repro cost minutes and eliminated Forgejo/TLS/443/namespace as factors —
  do it *before* the twelfth doas batch, not after.
- **Name the layer your bypass skips.** ClusterIP bypasses validated nothing
  about the gateway; the realm failure proved it post-merge.
- **Pin-reuse is not staleness** (pins dated boot+8min = healthy); **duplicated
  same-tag progs are per-interface**, not stale generations; **`ip route get
  … from …` without `iif` lies**; **ptcpdump-on-TC is blind pod→host**.
- **Single-writer + explicit orders held throughout** (reads anyone, writes on
  order, merges human) — the incident never metastasized into a config war
  between lanes.

## Follow-up 2026-11-07 — CI ran green without touching the datapath (LANE-C)

The same dead leg later stalled CI itself (runner daemon fetch timeout) and
was routed around, not fixed: server `DEFAULT_ACTIONS_URL` + runner `--url`
both pinned to the ClusterIP IP literal (run 594: 13/13 success). Full
account in `odd/tasks/gateway-envoy-repair.md` L43, mechanism TIL in
`docs/til/2026-11-07-ci-fetch-via-clusterip-lane-c.md`, human-oriented
version in `docs/research/ci-recovery-lane-c-human-explanation.md`.
Revert condition for the pins: the Envoy leg above being fixed.

## 2026-11-11 — a `none_healthy` recurrence, measured

**Status: MEASURED.** Every value below was observed live, read-only, during
the incident window; no manifest, scrape, or rule was changed. Symptom:
`https://forgejo.athanor.local` returned HTTP `503` for ~1 minute around
12:20Z, while `git push` over `ssh://…:2222` worked in the same minute.

1. **The application never saw the 503.**
   `kubectl -n forgejo logs deploy/forgejo-forgejo --since=110m --timestamps`
   → 11393 lines total (the searcher was proven to match before absence was
   concluded). Inside the 12:18–12:32Z window: `200` responses from the
   workstation `192.168.100.239` (`gt/0.2.0`; `GET /api/v1/users/forgejo_admin`
   200 at 12:19:38, `GET /user/events` 200 at 12:25:05) and **zero 5xx lines**.
   The `503` was minted before the application.
2. **The counter names the mode.**
   `kubectl -n kube-system exec cilium-kn7sv -c cilium-agent -- cilium-dbg envoy admin metrics`,
   cluster `kube-system/cilium-gateway-internal-gateway/forgejo_forgejo-forgejo-http_3000`:
   `upstream_cx_none_healthy=12`, `upstream_cx_connect_fail=5`,
   `upstream_rq_timeout=0`, `upstream_cx_total=102`.
   `none_healthy` climbing means EDS had no healthy host, so no connection was
   attempted at all; `rq_timeout=0` rules out the pod→VIP hairpin arc of §1
   (deterministic 5.0 s upstream connect timeout from a pod).
3. **CLI surface, measured.** `cilium-dbg envoy admin` has exactly these
   subcommands: `certs`, `clusters`, `config`, `listeners`, `logging`,
   `metrics`, `serverinfo`. There is no `stats` subcommand —
   `cilium-dbg envoy admin stats` prints usage.
4. **Why SSH could not fail with it.** `:2222` is served by a `TCPRoute`
   (pure eBPF LB; `cilium-envoy` never sees that traffic —
   `apps/forgejo/base/networking/route-tcp-ssh.yaml`), while `websecure` is an
   `HTTPRoute` → EDS cluster → upstream socket to
   `forgejo-forgejo-http:3000`. Two different legs: a passing SSH push says
   nothing about HTTP health.
5. **Not the documented post-restart settling window.** That one is ~60 s
   immediately after `kubectl -n kube-system rollout restart ds/cilium`
   (`odd/tasks/gateway-envoy-repair.md` L47). The measured cilium start was
   11:08:02Z, over 70 minutes earlier ⇒ this is a **recurrence of the same
   `none_healthy` mode**: ~1 min, self-clearing, no restart, no recorded event.
6. **The `403` seen afterwards is benign.** `service.REQUIRE_SIGNIN_VIEW: true`
   (`apps/forgejo/base/helm-release.yaml:247`) makes Forgejo reject anonymous
   API calls; the precedent was measured against the ClusterIP with no gateway
   in the path (`odd/tasks/renovate-endpoint-clusterip.md:16`), and an
   authenticated `200` through the same gateway confirms the leg was healthy.
7. **Collection gap — found here, closed the same day.** At the time of the
   incident `infrastructure/controllers/core/networking/cilium/base/observability/scrapes/`
   covered agent, operator, hubble and hubble-relay only: there was **no**
   scrape for `cilium-envoy`, while `infrastructure/controllers/core/networking/cilium/base/observability/alerts-rules/cilium-rules.yaml` already
   referenced `envoy_*` series (`envoy_http_downstream_rq_xx`, L83–L85). Rules
   on uncollected series cannot fire, which is why this window was found by an
   agent tripping over it instead of by an alert.
   **Closed 2026-11-11 (PR #381), verified after the merge, in this order:**
   the `VMServiceScrape` and the `VMRule` reconciled within 15 s;
   `count(envoy_cluster_upstream_cx_total)` went from 0 to **25 series** ~60 s
   later (the keep-list, not all ~700 Envoy series); `up{job="cilium-envoy"}` =
   **1**; vmalert reports group `cilium.envoy.upstream.rules` with **4 rules,
   `health: ok`, `state: inactive`**, evaluated every 30 s, and the previously
   dormant `cilium.envoy.rules` group now evaluates too. An empty `envoy_*`
   query is now a collection defect with an alert (`CiliumEnvoyScrapeDown`)
   instead of a silent reading.

**Not established by this evidence.** Why readiness flapped in that minute:
EndpointSlice history is not retained, and the kubelet event aged past the
~1 h event TTL before it was read. This section records the measured mode and
its discriminator, not a root cause.
