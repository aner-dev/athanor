# FINAL (posted) — reply to joestringer on cilium/cilium#49872

> "At first glance this looks like it simply breaks L7 functionality. Exactly
> what have you tested?"

Fair question — here's exactly what was tested, all on the live single node
(Cilium 1.20.4, k3s, kernel 7.1.9, Tailscale co-tenant). I ran every command
below myself and observed each result; the agent I'm working with drafted this
prose from my measurements (AIL:3, details in the PR body).

1. **Mark-probe matrix** — plain TCP socket to pod:3000, same route/source,
   one `SO_MARK` at a time: `0x0`/`0x80b00`/`0xa00`/`0x80000`/`0x35550f01`/
   `0x35080f01` all establish; only `0x200` fails, at `connect` (ENETUNREACH
   via table 2004), not on the reply. The mark alone never breaks delivery —
   so the exclusion can't break L7 by mark alone; the L7 path carries
   `0x0f00`-class marks that establish fine.
2. **Transparent-vs-plain A/B** — same socket/route/source/mark, fixed sport,
   `IP_TRANSPARENT` as the only variable, four `-j LOG` checkpoints: plain
   establishes (PRE `0x35550f01` → PRE2 `0x35080f01` → POST/FLT/END);
   transparent times out (PRE → PRE2 `0x80200`, nothing after) while the
   socket lives, one complete pass after it dies. Reproduced without Envoy
   in 12 lines.
3. **Conntrack arithmetic** — `mark=0x80000` on the flow confirms the
   `CONNMARK --restore-mark --nfmask 0xff0000` re-OR.
4. **Martian 1:1** — `in_martian_src` delta equals lost SYN-ACKs exactly
   (+5/5; +4/0 in the sysctl A/B); snmp stays flat on this path, which is why
   this class is invisible.
5. **Sysctl A/B + OR cell** — guard removed in both rows: `all=1` → timeout
   +4, `all=0` → establishes +0, PRE2 `0x80200` identical; then `all=0` +
   ingress-veth `=1` → timeout +4. So the mark is consulted iff
   `all||ingress-dev`, and L7 establishes in every row except the
   clobbered+consulted one.
6. **Post-guard service** — 503/5.004s → 200/302 in 4–13ms on every Gateway
   host; L7-CNP backends (flux, longhorn, registry) still enforced; martians
   0/attempt.

Not tested: the 17 goldens are `addProxyRules` input fixtures, not generator
expectations (read, not assumed) — say which test you prefer and I'll add it.
Q1–Q3 as in the body: the rule targets original-direction pod traffic (a
local reply needs no redirect); `0x80200` has no consumer anywhere; if the
reply must carry to-proxy, tell me the layer and I'll rework to table 2004.

## Template/AI-policy status (posted in the PR body edit)

- [x] Submitting-a-PR read; AI Policy followed; DCO signed (commit verified).
- [x] Fixes: cilium/cilium#49784; release-note provided.
- [x] Tested live as above (kind N/A — needs a real node with the agent chain).
- [x] AI disclosure: **AIL:3** — AI drafted prose inside a structure I fully
  laid out, from measurements I ran and observed myself. I take personal
  responsibility for the content.

Posted as `issuecomment-6691726517` (AIL:3, 2026-11-06). No repostear; esperar respuesta joestringer.
