# Postmortem: Gateway 503/5s arc — proxy-return (11-04) + mark clobber (11-06)

Date: 2026-11-06. Node: athanor-node-01 (Artix/OpenRC, kernel 7.1.9-artix1-2,
Cilium 1.20.4, tailscaled 1.104.1). Status: both incidents closed, service green,
one upstream PR open (`cilium/cilium#49872`), three measurements still open
(writer-trace in this boot, wiper identity, 7.1.9 line-pin).

This document narrates the whole arc end to end. Mechanism detail lives in
`docs/til/2026-11-06-transparent-socket-mark-clobber.md`; the executable log lives
in `odd/tasks/cilium-gateway-upstream.md` L1–L51 plus the next-round session
(Engram `tailscale-src-valid-mark-causality`, obs 1441). Nothing here is shortened
for readability on purpose: synthesis happens later, context loss is forever.

## TL;DR

Two different bugs produced the identical symptom (every Gateway host → `503` at
exactly 5.0s, `upstream_cx_connect_timeout` +1 per request) four days apart, and the
first fix's persistence story is what exposed the second bug. Incident 1 (11-04):
`cilium-envoy` stamps egress-proxy mark `0x80b00` on Gateway upstreams; without
IPsec/WireGuard Cilium never installs the egress from-proxy route, so the reply
marked `0x0a00` is forwarded via table 2005 instead of delivered — fixed with
`ip rule prio 9 fwmark 0x0a00/0xfff000 lookup local` persisted in
`/etc/local.d/`. Incident 2 (11-06, first reboot after incident 1): the SYN-ACK
enters mangle PREROUTING with `0x35550f01`, Cilium's `CILIUM_PRE_mangle`
`-m socket --transparent` rule matches the *connecting* transparent socket and
clobbers the mark to `0x200`, the following `CONNMARK --restore-mark
--nfmask 0xff0000` re-adds `0x08` → `0x80200`, and `fib_validate_source`
resolves the *source* with that mark, lands in table 2004 (`local default`,
not unicast) → `-EINVAL` → silent martian source drop between mangle
PREROUTING and mangle INPUT. The drop needs `src_valid_mark=1`, which is set by
**Tailscale** on every startup (not by Cilium, not by any file). Fix: narrow
guard `-m mark --mark 0x0f00/0x0f00 -j RETURN` first in `CILIUM_PRE_mangle`,
converged every minute by cron (a reconciler, not a boot hook — the chain is
rebuilt by the agent). Doctrina OR (`all || dev`) measured on this kernel:
`all=0 + veth=1` kills, `all=0 + devs=0` saves.

## Timeline

- **11-02** — L7 flows stall post-reboot (SYN_RECV pile-up, BPF CT `Tx 0`). k3d
  repro (this track) proves L7-wide stall vs L4-healthy, bisects 1.20.2 identical
  (not a patch regression), isolates the gateway-Envoy→pod leg as CNP-independent.
  Peer track ships L4 workaround; issue `cilium/cilium#49784` filed.
- **11-04 a.m.** — Knob series on the live node, all no-ops: `bbrHostNamespaceOnly`
  (#292), `hostLegacyRouting` (#295), `tproxy: false` (#297), all reverted (#299).
  Root cause found same evening: `fwmark:0x80b00` + missing egress-proxy route
  (`requireFromProxyRoutes` only installs it with IPsec). Fix: `ip rule prio 9`,
  persisted via `/etc/local.d/cilium-proxy-return-rule.start`. Gateway green
  (forgejo 200/3.2ms). Postmortem `postmortem-2026-11-04-gateway-proxy-return.md`.
- **11-05** — Follow-up comment with `requireFromProxyRoutes` analysis; cleanup
  (probe VIP revert #302); durability question left open (will `local.d` survive
  a real boot?).
- **11-06, first real reboot** — persistence answer: YES for the ip rule, but ALL
  Gateway routes return to `503` at 5.0s with the rule present and first.
  L23–L33: dead ends in sequence — EDS correct, backend 200 direct, socket
  identical `0x80b00`, `ip route get … mark 0xa00 → local` (mark-path exonerated),
  rp_filter all-0 (H2-rp dead), doas.d dead files (opendoas has no CONF_DIR),
  wrapper exception, real `permit` line.
- **11-06 midday** — L34–L40: five checkpoints (PRE/PRE2/POST/FLT/END), mark
  mutation `0x35550f01 → 0x35080f01` isolated to `CONNMARK restore`, 5:1/6:1
  PRE:POST asymmetry, mark-probe matrix kills the mark hypothesis (only `0x200`
  fails, and on the SYN, not the reply), `IP_TRANSPARENT` A/B reproduces without
  Envoy, PRE2-after-the-chain reads `0x80200` with the socket alive, martian 1:1
  (`+5` per 5 lost), first (wrong) fix `ip rule prio 8 … to <node-IP>` proven a
  no-op, correct fix identified (guard +/`src_valid_mark=0`), TIL + skill written.
- **11-06 afternoon** — Upstream comment `6661634566`, guard script + tests,
  systemd→cronie correction (OpenRC), PR #49872 as DRAFT with the open kernel
  question stated, loop validated live (18:02, repair #1, cause of loss unknown),
  A/B sysctl pins the mechanism + Tailscale (`6670000237`), PR body rewritten and
  undrafted, PRs #304/#305 merged, TIL amended with the Tailscale owner (24a1a847).
- **11-06 next-round (this session)** — six gaps closed: P1 matrix (`all=0+veth
  `lxc0c767f7eaab2`=1` → FAIL +4 vs L49 `all=0/devs=0` → OK +0; OR measured),
  P2 code pin (`IN_DEV_SRC_VMARK` = ORCONF, `ip-sysctl.rst` max(), default 0;
  general, 7.1.9 line-pin open), P3 writer-trace (tailscaled `router_linux.go`
  `Set()` + strings + boot-order; no in-boot trace = INFERIDO-fuerte), P4 wiper
  forensics (~30 min period + one chain-absent; cause open; log has no
  timestamps), P5 layer verdict (iptables, not table 2004), P6 draft (this doc
  set). Invalid probe caught (stale `POD_IP` default → tiro al aire, fixed with
  live kubectl discovery). Node restored: `all=1`, devs `0`, guard FIRST,
  gateway green.

## Incident 1: proxy-return (11-04)

`cilium-envoy` (hostNetwork, external DaemonSet) stamps Gateway/Ingress upstream
sockets with `SO_MARK 0x80b00` = identity `ingress` (8<<16) + `MARK_MAGIC_PROXY_
EGRESS` (`0x0b00`). The reply comes back marked `0x0a00` and matches
`ip rule 10: fwmark 0xa00/0xf00 lookup 2005`, whose only route is
`default via <cilium_host> dev cilium_host` — forwarded, never delivered.
`pkg/proxy/routes.go:requireFromProxyRoutes` installs the egress from-proxy rule
**only when IPsec is enabled** (WireGuard installs ingress only; the earlier
"IPsec or WireGuard" telling was wrong). Native-routing + Envoy + no encryption
= mark always stamped, route never installed. Silent by design: no monitor drop,
no NAT entry, no netfilter counter, TCP counters flat. Fix (narrow, reversible):
`ip rule add priority 9 fwmark 0x0a00/0xfff000 lookup local`, persisted in
`/etc/local.d/cilium-proxy-return-rule.start` (precedent: two other cilium
`local.d` scripts). Removal condition: Cilium installs the egress-proxy route
without requiring encryption.

## Incident 2: mark clobber (11-06)

Full chain, every link measured (checkpoints GWDIAG-PRE/PRE2/POST/FLT/END,
`-j LOG` position 1 vs appended, conntrack by exact sport, `ss -tnpe`):

1. Envoy upstream socket is `IP_TRANSPARENT` (A/B: transparent reproduces,
   plain establishes — same route, source, mark, dest, fixed sport).
2. SYN-ACK enters mangle PREROUTING with `0x35550f01` (BPF-stamped on the veth:
   identity high bits + magic `0x0f00`).
3. `CILIUM_PRE_mangle` rule `… -m socket --transparent … -j MARK --set-xmark
   0x200/0xffffffff` ("any->pod redirect proxied traffic to host proxy")
   matches while the transparent socket exists → mark `0x200`.
4. `CONNMARK --restore-mark --nfmask 0xff0000` re-ORs connmark `0xff0000` bits
   (`0x080000`, from SYN `0x80b00`) → `0x80200`. Conntrack confirms
   (`mark=524288=0x80000`, ASSURED on healthy flows).
5. `fib_validate_source` resolves the *source* (pod IP) with the skb mark →
   table 2004 → `local default dev lo` ≠ unicast → `-EINVAL` → martian source,
   between PREROUTING and INPUT. Visible ONLY in
   `/proc/net/stat/rt_cache:in_martian_src` (1:1 with lost packets; snmp
   `InAddrErrors`/`InCsumErrors` stay +0 on this path).
6. Socket dead → rule stops matching → mark `0x35080f01` → delivered. Hence the
   invariant asymmetry "N PRE without POST while alive + 1 complete when dead"
   (5:1, 6:1, 4+1 across runs).

Fix, by increasing scope (none applied except T1): (T1) guard
`iptables -t mangle -I CILIUM_PRE_mangle 1 -m mark --mark 0x0f00/0x0f00 -j RETURN`
— applied live, gateway 503/5.004s → 200/302 in 4–13ms, probe transparent
OK, martians 0; (T2) `all.src_valid_mark=0` (verified equivalent, broader blast
radius); discarded: prio-8 `to <node-IP>` rule (fixes forward lookup, the
source-validation lookup is what kills — measured no-op), unicast routes in
2004 (breaks ingress-TPROXY which needs `local`), `to 10.42.0.0/16` rule
(node and pods share /16).

Durability: the guard lives inside a Cilium-owned chain, so it needs a
**reconciler, not a boot hook** (`scripts/cilium-pre-mangle-guard.sh`
status|converge|remove + `scripts/cron/cilium-pre-mangle-guard.cron`, OpenRC
cronie, doas exception, NTFY via root-only env file). Validated against a real
loss (18:02 repair #1). Counter `repaired-total` is the frequency instrument.

## The three false conclusions (earned)

1. **Mark-dependence** — `fwmark 0x80b00` on the stuck socket + `0x200 →
   ENETUNREACH` looked like the mark itself kills. Mark-probe matrix (L37):
   `0x80b00`, `0x35080f01`, `0x80200` all establish on plain sockets. The mark
   alone never kills; transparency is the trigger, the consulted mark the bullet.
2. **FIB-destination exoneration** — `ip route get <dst> mark X` without `from`
   says `local` for packets that die. Three times this command lied (L28/L37/
   L39). For ingress FIB, only `rt_cache` martians measure.
3. **rp_filter** — silent martian smell + Tailscale-shaped rules. Killed by
   `all=0/cilium_host=0/lo=0` (L30/L33) plus martians living in `rt_cache`
   where snmp never looks.

Plus four instrument traps: PRE-position-1 blindness (needs appended twin),
snmp-zero ≠ no-drop, `ss`-before-connect race (retry loop in wrapper), pasted
`&&` chains splitting at 158/128/104/94 chars (80-char budget, rule 7/8).

## The co-tenant: Tailscale

`tailscaled` ≥ v1.98.0 writes `net.ipv4.conf.all.src_valid_mark=1` on every
startup, unconditionally (plain nodes too), via `wgengine/router/osrouter/
router_linux.go:Set()` (`writeSysctl(..., "1")`, PR tailscale#19537, commit
`33342aec3`; part of the connmark/rp_filter workaround PR #18860). `Close()`
deletes connmark rules but never resets the sysctl (sticky). Local binary
1.104.1 contains the string plus `warning: failed to enable src_valid_mark`
(strings MEDIDO); `/etc/sysctl.d/*` contains no `src_valid_mark` (writer is
runtime, not file — MEDIDO); `tailscaled` started ~boot+6min with `all=1`
present after (order MEDIDO, causality INFERIDO-fuerte). Independent
confirmation: `tailscale/tailscale#19796` (open, team acknowledged) documents
the same breakage class on other fwmark+policy-routing hosts, including a
k3s+Cilium-L7 reporter and a TPROXY reporter, both with the same silent
signature and the same `in_martian_src`-only visibility. Docs URL for the
Tailscale requirement: open (the requirement is implemented and code-justified,
no public doc URL found).

Semantics (P2, MEDIDO-general): `IN_DEV_SRC_VMARK` = `IN_DEV_ORCONF` =
`ALL || DEV` (`include/linux/inetdevice.h:104,89-94`, torvalds master);
`ip-sysctl.rst`: "The max value from conf/{all,interface}/src_valid_mark is
used. Default 0." So `all=1` suffices AND `dev=1`-on-ingress suffices. Measured
on this kernel (P1): `all=0 + lxc0c767f7eaab2=1` → transparent FAIL +4
martians (sport 45701, guard absent) vs `all=0 + devs=0` → OK +0. 7.1.9-artix
exact line-pin: open (no source tree at hand — declared, not inferred).
Prediction for controls: non-ingress `dev=1` (cilium_host/lo/eth0/tailscale0)
saves; only the reply's ingress veth kills.

## Upstream state

- `cilium/cilium#49784`: mechanism comment `6661634566`, A/B+Tailscale comment
  `6670000237`. Our thread, secondhand peer data attributed.
- `cilium/cilium#49872` (OPEN): one-line exclusion (`! --mark
  MagicMarkIdentity/MagicMarkHostMask` next to encrypt/`MarkSkipTProxy` skips)
  + regression test; `go test ./pkg/datapath/iptables/...` green, `go vet`
  clean; 17 goldens verified as `addProxyRules` *input* fixtures, untouched.
  Q1 (intent: rule is for original-direction pod traffic, a local reply needs
  no redirect), Q2 (`0x80200` has no consumer — invalid-by-construction),
  Q3 (reply must carry to-proxy? then rework to table-2004 unicast for pod
  sources preserving ingress-TPROXY `local`; say the layer). Maintainer
  (joestringer): "looks like it simply breaks L7, exactly what have you
  tested?" + PR template/AI-policy checkboxes — draft reply in
  `docs/upstream/49872-reply-joestringer-draft.md`, NOT posted.
- Tailscale#19796: open, suggestions (scope to subnet-router/exit-node, opt-out
  flag) match ours.

## Harness and design output (tracked)

- ADR-110 amendment (merged): persistence follows the loss event; instance 1
  (`local.d`, event=boot) vs instance 2 (cron reconciler, event=chain rebuild);
  OpenRC correction recorded (systemd units shipped, host has no systemd).
- `watcher-scripts.md` +3 gaps (alert-path independence: never behind the
  watched gateway; install vehicle: versioned `/etc/cron.d`, no dotted suffix,
  target in `/usr/local/sbin`; endpoint filtering: ntfy prints the topic —
  verify shape, never value) + TIL `2026-11-06-standard-caught-the-wrong-sink`.
- `shell-paste-harness` rules 7 (80-char budget, `&&` splits leave half-runs)
  + 8 (never paste a capability; value goes to a file, command references it).
- Skill `cilium-datapath-debug`: mark-clobber fingerprint, rungs 2b
  (`in_martian_src`) + 5b (appended LOG twin), Mark Map, four anti-patterns.
- Guard script + offline tests (3 real defects caught pre-touch: EPERM vs
  absent, `grep -qE` dash-pattern, duplicate guards).
- Doas mold (this session, recorded for `AGENTS.md`): relay human per
  operation; narrow exceptions only (command + exact args, e.g. wrapper paths,
  L49's `sysctl -w <key>=<0|1>` lines); blanket `permit cmd sysctl/iptables`
  refused on the single node; experiment lines revoked after use (L51).
- Instrument fixes: wrapper POD_IP live discovery (`diag-gateway-synsack.sh:21`;
  stale default `10.42.253.29` cost one invalid probe — invalidated, not
  interpreted); guard log still needs timestamps (one-line change, open).

## Open items (honest)

1. Writer-trace in this boot (auditctl/bpftrace watcher, or stop/start
   tailscaled — disruptive, needs authorization). Verdict stands as
   INFERIDO-fuerte.
2. Wiper identity: ~30 min periodic guard loss + 1 chain-absent; candidates
   Cilium rebuild vs tailscale netfilter sync vs manual; needs timestamped log
   + correlation with agent restarts. Human question pending for the
   12:11→18:03 window (manual `-D`/restore?).
3. 7.1.9-artix exact line-pin + `git log -S SRC_VMARK` history.
4. Non-ingress control cells (predicted save — cheap, needs relay).
5. Upstream replies (#49872 Q1–Q3 + joestringer test question) and template
   checkboxes; nothing posted or pushed from here.
6. `NTFY_URL` rotation hygiene (topic leaked once via split paste; rotation is
   a human decision — rotating without fixing the instrument re-leaks).

## Lessons (the portable part)

1. If the drop depends on a sysctl, find **who writes it** — binary strings,
   upstream code, boot order. An empty `/etc/sysctl.d` grep is not "nobody".
2. If the mark changes between hooks, the FIB that matters may be the
   **source** lookup; `ip route get` without `from` lies both ways.
3. A zero counter proves nothing if the drop doesn't live in that counter;
   ask which counter *could* count it (`rt_cache`, drop reasons, eBPF).
4. Temporal asymmetry ("dies alive, lives dead") points at `-m socket` matches.
5. `all=1` by a co-tenant is a node-global change — document the combination,
   not the component ("Cilium + Tailscale = Gateway L7 down").
6. Reconcile conditions, hook events (ADR-110). Instrument the frequency
   (monotonic timestamped log), not just the state.
7. Capture long, synthesize later (this document). Never the reverse.
