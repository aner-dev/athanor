# ROI: `bpf.hostLegacyRouting: true` on this single-node homelab

**Status:** curated note, 2026-11-04. Decides nothing by itself — it feeds the
merge gate in `odd/tasks/gateway-envoy-deep-fix.md` (T2).
**One-line verdict:** the throughput/latency/CPU cost is real but irrelevant at
homelab packet rates; the *functional* interaction (BBR needs eBPF host routing)
is the actual cost; lack of causal evidence — not performance — is the reason
to gate PR #290.

## 1. What the knob changes (5 lines)

- `false` (live): `cil_from_host`/`cil_to_host` TCX progs do FIB + `bpf_redirect`,
  bypassing host-namespace netfilter entirely (upstream: "fully bypass iptables
  and the upper host stack", "packets no longer hit the netfilter tables").
- `true` (PR #290): progs return `CTX_ACT_OK`; replies traverse PREROUTING/mangle
  (`-m socket --transparent → MARK --set-xmark 0x200`, verified present L4),
  raw NOTRACK, policy tables 2004/2005/52, `xt_socket` match to the Envoy
  `IP_TRANSPARENT` socket (`xt_socket` present on node, verified 2026-11-04).
- Live values: `Routing: Network: Native Host: BPF`, TCX, KPR strict,
  `EDT with BPF [BBR]`, BPF masq, external Envoy hostNetwork, `bpf-lb-sock:false`.
- Endpoint (pod-side) BPF programs are **unchanged** either way — only
  host-namespace routing moves.
- `legacy:true` = *more* compatible (netfilter-hook features work again), not
  less secure. The price is CPU-per-packet, not attack surface.

## 2. Measured costs (upstream, and why the scale doesn't transfer)

Source: Cilium CNI benchmark (docs.cilium.io benchmark page; Ryzen 9 3950X,
100 Gbit/s back-to-back, kernel 5.10; configs `Cilium` = eBPF host-routing vs
`Cilium (legacy host-routing)`, both KPR + No CT):

| Test | Finding | Transfers to us? |
|---|---|---|
| TCP_STREAM 1/32 streams | Both near line rate; difference is *CPU to reach it* | **No.** Our NIC is `r8169` 1 Gbps; either mode reaches line rate asleep. |
| TCP_RR (latency proxy) | eBPF ≈ baseline rate, marginally more CPU | **No.** Per-packet µs delta drowns in homelab RTT noise. |
| TCP_CRR (conn setup storm) | **Biggest gap** — iptables per-connection cost + cache; worst case under SYN floods | **No.** Our connection rate is tens/min, not 100k/s. |
| CPU normalized @50 Gbit | eBPF saves a visible slice of 32 threads | **No.** 12 threads mostly idle; a few % of net-processing CPU is unobservable. |

Translation: at our packet rate the benchmark delta is measurement noise.
Any `iperf3` stress test would show a difference; serving a portfolio, Forgejo
pipelines, and Grafana never will.

## 3. The REAL cost on this node: BBR, not throughput

- Upstream tuning guide: **"BBR also needs eBPF Host-Routing"** (socket
  association must survive to the FQ qdisc on the physical device).
- Live: `BandwidthManager: EDT with BPF [BBR]`, `enable-bbr:true`,
  `enable-bbr-hostns-only:false` — BBR is on for pods, not just host.
- Flipping to legacy risks silently degrading pod TCP congestion control.
  That is a *functional* regression candidate, not a benchmark footnote —
  and it is untested (H2 lives in the deep-fix ODD for exactly this reason).

## 4. DeepSeek eval (the "indistinguishable on single-node" claim)

| DeepSeek sub-claim | Verdict |
|---|---|
| Degradation invisible in daily homelab use; only matters at high pps / multi-node | **Correct.** Matches the benchmark scale argument in §2. |
| Pod-to-pod already uses eBPF either way; only pod→host path changes | **Correct.** Endpoint progs untouched; host-ns routing is the only move. |
| CPU is slack (27 GiB, idle cores) so the saving is worthless here | **Correct.** |
| "Cost is irrelevant, merge for compat if needed" | **Half-right, misleading as decision advice.** The perf cost is indeed irrelevant — but perf was never the objection to #290. The objections are (a) unproven causality (precedents weak/contradictory, trigger unidentified), and (b) the untested BBR interaction. Merging "because it's cheap" skips both. |

Useful as a perf FAQ; **not** a merge justification. Keep it linked, don't let
it close the evidence gate.

## 5. What the knob would fix — and what it wouldn't

Would fix (mechanism): reply demux that depends on netfilter hooks —
mangle MARK restore, `xt_socket` transparent-socket match, policy-table lookup
— currently bypassed by BPF host routing (H1; needs the A1 mangle-counter
discriminator before merge).
Would **not** fix: a socket-lookup bug *below* netfilter (kernel 7.1 TCP stack
or TPROXY match itself — note legacy **adds** an `xt_socket` dependency, so if
that match is what's broken, legacy fails too); an Envoy upstream socket-option
fault (xDS already proven identical); anything in the pod (kubelet probes prove
pod health continuously).

## 6. Decision rule (binding on the ODD, not here)

Merge #290 **iff** T2 gate passes: A1 shows frozen mangle counters during a
failing curl (reply never consulted netfilter) AND S1+repro go green
post-reconcile with revert ready. Otherwise revert + H2 (BBR scope) → kernel
forensics. Perf never enters the rule.
