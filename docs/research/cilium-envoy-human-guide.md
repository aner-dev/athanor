# Cilium–Envoy Human Guide (active recall)

Studied by the human during the `fix/gateway-envoy-repair` incident (2026-11-02/03).
Purpose: agents running future mentor sessions MUST know which concepts are already
established, so they drill (active recall) instead of re-teaching. Rule: ask the Recall
prompt, let the human answer FIRST, then correct with tradeoffs and cite file:line or ADR.
Never reveal the answer before the human attempts it.

## 1. Signature: EDS-healthy + connect_timeout ⇒ look BELOW L7

Healthy endpoints with deterministic TCP connect timeouts (5.0s, not instant) means the
L7 routing is fine and the handshake never completes. An HTTP routing bug gives an
instant 503 (`no_route`), never seconds of silence.
Recall: `curl` returns 503 after exactly 5s with EDS endpoints healthy — which layer do
you investigate first, and what single counter confirms it?

## 2. Differential counter attribution

Read Envoy stats, fire exactly ONE curl, read again. The delta IS the diagnosis:
`+1 cx_connect_fail / +1 upstream_cx_connect_timeout / +1 rq_error / +0 rq_success` =
socket never completed. Technique beats log-diving: one controlled stimulus, observe.
Recall: which four counters move per failed curl in our incident, and what does each prove?

## 3. `lb_healthy_panic` with healthy EDS

Panic mode with populated endpoints means "hosts failed so consistently I stopped
trusting health-checking" — NOT "no endpoints". Distinguish from `no_healthy_upstream`
on an empty cluster.
Recall: EDS shows 1/1 healthy yet `none_healthy` climbs. Contradiction or consistent? Why?

## 4. TPROXY as a 4-piece system that fails SILENTLY

Mark (`0x200` via mangle) → policy routing (tables 2004/2005/52) → `local` route →
`IP_TRANSPARENT` socket. If any ONE disagrees, SYN goes out, SYN-ACK comes back, nobody
claims it, timeout. Nobody refuses anything — hence no `connection_refused`, ever.
Recall: name the four pieces and describe the exact symptom of each one missing.

## 5. Observed live values (this cluster, single-node, Cilium 1.20.x)

`cilium_host` = `10.42.61.59/32`; upstream SYN sourced from `.61.59` (partial
transparency: front preserves client identity, upstream is SNAT'd to host-side IP);
`local 10.42.61.59 dev cilium_host` present in table local; mangle
`-m socket --transparent → MARK --set-xmark 0x200`; raw NOTRACK on
`0x200/0x800/0xa00`.
Recall: why does the upstream socket source from `cilium_host` instead of the client IP,
and what does that imply for reply demux?

## 6. NOTRACK ⇒ empty conntrack is NORMAL; BPF CT is the truth

Proxied flows skip conntrack by design, so `0 SYN_SENT` in `conntrack -L` proves nothing.
Read `cilium-dbg bpf ct list` instead; the `ProxyRedirect` flag marks proxy flows.
Same trap: kubelet probes share src IP `cilium_host`, polluting CT diffs — disambiguate
by identity/process (`ParentProc`, `ss -tnp`), never by IP alone.
Recall: conntrack shows nothing during a failing curl. Evidence of no traffic, or expected?
What do you read instead, and how do you exclude kubelet noise?

## 7. Stuck SYN-SENT + SYN-ACK seen at stack = reply-path demux (the 1-meter stretch)

`ss` shows SYN-SENT owned by `cilium-envoy`; monitor shows SYN reaching the pod and
SYN-ACK reaching the host stack; the socket never completes. The fault is strictly
stack→socket delivery (mark/socket match, BPF redir, local routing) — everything
upstream of the stack is proven working.
Recall: list what this observation combination RULES OUT, in order.

## 8. BPF generations: detached = inert UNTIL proven consulted

Agent restarts create new pinned-map generations; old maps/progs linger detached.
`bpftool` truncates names to 15 chars (`ct4` ambiguity cost a roundtrip); `bpftool net show`
+ TCX link state decide what is actually attached — dates and IDs don't.
Operational gotcha: `head -N` breaks when pasted to zsh (use `grep -m`).
Recall: two `cilium_ct4_glob` maps exist (ids 43, 7583). What single check decides whether
the stale one matters?

## 9. Reboot as the state-vs-deterministic judge

Reboot wipes ALL pinned/kernel state (blank slate). Same symptom after reboot ⇒ not state:
code, config, or kernel. It killed 80% of the hypothesis space in one move (flush CT,
agent restart, Envoy recreate all no-ops).
Recall: after a clean reboot the 503/5.0s persists. What did you just prove, and what are
the only remaining categories?

## 10. `Programmed ≠ datapath healthy`, `EDS ≠ healthy upstream`

Gateway `Programmed=True` means "config delivered to Envoy", not "traffic flows".
EDS healthy means "endpoints known", not "endpoints reachable". Both confusions cost hours
in past incidents (CEC saga, L7 outage).
Recall: Gateway shows Programmed, EDS shows healthy, curls 503. Name two distinct faults
compatible with ALL THREE facts.

## 11. `ip route get ... from ...` without `iif` LIES

Bare `from` without `iif` can return `Network is unreachable` for a reply path that
resolves fine with `iif cilium_host`. Always test the reply direction WITH the ingress
interface. Same family: `rp_filter` must be checked per-interface (here: 0 everywhere).
Recall: forward lookup works, reverse lookup fails. Bug or quirk? What is the correct
command?

## 12. ptcpdump-on-TC is BLIND to pod→host

On TC backends it captures host→pod only; return traffic (even proven-delivered ACKs) is
invisible. It proves the way out, never the way back — pair it with `cilium-dbg monitor`
(verdicts both directions) for the return leg.
Recall: ptcpdump shows SYNs but zero replies during a curl that (per monitor) got
SYN-ACKs. What do you conclude about the capture, and what tool covers the gap?

## 13. Forensic time-bounding (how to date a sudden break)

Worked ≤ Oct 31 (merged PRs needed green CI through the gateway) → dead Nov 02.
Narrow with: runner log first-`failed to fetch task` timestamp, Flux Kustomization last
healthy revision, Forgejo Actions last-green run (human, UI), `journalctl --list-boots` +
`uname -r` per boot + `pacman.log` (kernel change? rolling release).
`kubectl get events` is USELESS retroactively (1h TTL — snapshot events FIRST in any incident).
Recall: the break window is Nov 01–02. Name three agent-runnable commands that narrow it
to hours, and one check that only the human can do.

## 14. Scope by listener: `:9444` healthy vs `:443` dead ⇒ per-cluster, not global

NTFY `:9444` returns 200/5ms and gateway SSH works while `:443`→Forgejo/Grafana times out.
Envoy-as-process and the generic datapath are fine; the fault is the `:443` route/cluster
config (or its upstream socket options). Next experiment (still pending): diff
`config_dump` of the healthy cluster vs the broken one — one diff away from the bug, or,
if identical, the fault drops to the kernel.
Recall: why does a working `:9444` EXCLUDE a generic Envoy→pod datapath break? What is
the single next comparison to run?

## Open threads (NOT yet proven — do not quiz as facts)

- #285 merge correlation (dropped L7 allow-all on `:3000` inside the break window):
  temporally suspicious, deprioritized on CNP-independence grounds — the per-packet
  verdict experiment (`monitor --related-to` Forgejo identity during a curl) was never run.
- `config_dump` `:9444` vs `:443` diff: pending, owned by fresh session.
- Kernel change on Nov 01: pending human check (`pacman.log`, boots).
- Upstream follow-up `cilium/cilium#49784` with evidence bundle: pending explicit consent
  (public post).

## Drill protocol for future sessions

1. One Recall prompt at a time; human answers first, from memory, no peeking.
2. Agent corrects: right / wrong / workable-but-improvable + the platform WHY + cite
   (file:line, ADR, or this guide's section).
3. A wrong answer on sections 4, 6, or 7 pauses the session: re-teach with ONE minimal
   example before continuing (per mentoria skill L1→L3 hint escalation).
4. Close with: concepts re-verified, gaps found, what to drill next; save delta to Engram.
