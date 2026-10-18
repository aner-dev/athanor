# TIL: Hubble `fe80:: <> ff02::2 Unsupported L3 protocol DROPPED` is expected kernel noise

Date: 2026-10-16. Seen during `fix/8000-egress-deny` verification (`hb observe --verdict DROPPED -f`).

## What you see

```text
Oct 16 18:26:02.773: fe80::c088:f1ff:fe0b:4693 (ID:78719) <> ff02::2 (unknown) Unsupported L3 protocol DROPPED (ICMPv6 RouterSolicitation)
```

`fe80::/10` = IPv6 link-local, `ff02::2` = all-routers multicast, `ICMPv6 RouterSolicitation` = RFC 4861 neighbor discovery.

## Why it happens (verified, not guessed)

1. Node kernel has IPv6 enabled (`/proc/sys/net/ipv6/conf/all/disable_ipv6 = 0`). Linux auto-configures a `fe80::` address on every veth and sends Router Solicitation on interface-up, independent of Cilium or pod IPAM.
2. Cilium datapath has IPv6 compiled out: live `cilium-config/enable-ipv6: "false"`, `Masquerading [IPv4: Enabled, IPv6: Disabled]`, pods are IPv4-only (`10.42.0.0/16`).
3. With `enable-ipv6=false`, `bpf_host.c`/`bpf_lxc` drop the IPv6 ethertype as `DROP_UNKNOWN_L3` ("Unsupported L3 protocol", `pkg/monitor/api/drop.go:139`) BEFORE policy evaluation, in both directions. Upstream: cilium/cilium#33155, PR #46473; Cray runbook shows the byte-identical line.
4. No `CiliumNetworkPolicy` or `CiliumClusterwideNetworkPolicy` can allow it — the drop happens before policy. This is by design on an IPv4-only cluster.

## How to tell it apart from real drops

- Noise: reason `Unsupported L3 protocol`, L3 `fe80::/ff02::`, message `ICMPv6 RouterSolicitation`. Ignore.
- Real policy drops: reason `Policy denied` / `policy-verdict:none ... DENIED` with TCP/UDP ports (`:8000`, `:50443`, `:9443`, `:6443`). Investigate those.

## Filter for signal

```bash
# hide the v6 noise, keep policy drops
kubectl -n kube-system exec ds/cilium -c cilium-agent -- hubble observe --verdict DROPPED --since 5m | grep -v "Unsupported L3 protocol" | tail -30
```
