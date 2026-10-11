# TIL: traceroute doesn't rule out CGNAT — compare WAN vs. public instead

- **Date:** 2026-10-11
- **Context:** diagnosing whether the homelab ISP link sits behind CGNAT, to decide a VPS purchase.

## What confused me

Public IP was `45.x.x.x` (public ARIN space) and no hop in the
traceroute started with `100.` — so I concluded "no CGNAT". That
conclusion was wrong.

```
traceroute -n 1.1.1.1
 1  192.168.100.1   <- my router
 2  11.11.0.1       <- ISP-internal box
 3  45.x.x.x        <- already public space
```

No `100.64.0.0/10` anywhere, public address two hops out. Looks clean.
It isn't conclusive.

## Root cause

The router's **WAN IP** (disclosed via UPnP) was `11.11.1.70` — ISP-internal
space — while the internet-visible IP was `45.x`. WAN ≠ public proves an
upstream NAT, regardless of which ranges appear in traceroute:

```bash
upnpc -s 2>/dev/null | grep -i externalipaddress
# ExternalIPAddress = 11.11.1.70   <- NOT the 45.x the internet sees
curl -s https://icanhazip.com      # 45.x.x.x
```

The ISP NATs with squatted `11.0.0.0/8` space (DoD range reused
internally, never publicly routed) instead of the RFC 6598 `100.64/10`
range. Functionally identical to CGNAT: a correct local port-forward
(`upnpc -a ...`, verified in the IGD) still failed the external check
(canyouseeme.org) because packets die at the ISP NAT, never reaching
my router.

## The gold test (order matters)

1. `curl -s https://icanhazip.com` → public IP.
2. `upnpc -s | grep ExternalIPAddress` (or the router status page) → WAN IP.
3. If WAN ≠ public → ISP NAT, stop theorizing. Hop analysis is supporting
   evidence only, never the verdict.
4. Confirm with an inbound probe: listener + external checker
   (canyouseeme.org) **after** a working local forward, to separate
   "no forward configured" from "ISP drops inbound".

## Lesson

**Never rule out CGNAT from traceroute alone.** Some ISPs don't use
`100.64/10` at all. The WAN-vs-public comparison is cheap, decisive,
and should run before any NAT verdict.
