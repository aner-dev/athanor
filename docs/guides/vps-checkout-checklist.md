# VPS checkout checklist (verify inside the cart, before paying)

Rule: provider pages move prices often (HostGator +47-103% Oct 2026,
netcup G12 retired). The cart total is the only truth. Screenshot or copy
each value into the ODD log before paying.

## 1. Price truth
- [ ] Net vs gross shown separately (EU VAT 19-25% changes everything).
- [ ] Entry price AND renewal price for the chosen term (12M vs 24M).
  Reject "intro" that doubles on renewal unless you accept it in writing.
- [ ] Setup fees (Contabo charges on monthly terms only).
- [ ] IPv4 fee line: included, or +EUR 0.50 (Hetzner-style), or +$3.65
  (cloud-style — reject for this use).

## 2. Network truth (the edge needs these)
- [ ] 1x public IPv4 static, dedicated (not NAT/shared).
- [ ] IPv6 prefix stated (nice-to-have for DERP later; absence is OK,
  document it).
- [ ] No provider-level firewall forced on (or one you fully control and
  can leave default-accept). If activation = default-deny, note the rule
  you must add (443/TCP first, 3478/UDP later).
- [ ] Post-purchase probe (5 min, before trusting): `nc -u` to 3478 and a
  TCP 443 handshake from the street. No provider documents "UDP 3478
  permitted" — every verdict until this probe is inference.

## 3. Threat-model truth (confirm against ~/sysadmin)
- [ ] Controller jurisdiction + DPA/AVV artefact available (Art. 28).
- [ ] Payment method vs your anonymity bar (card = ID-linked; check for
  transfer/crypto options and what each reveals).
- [ ] Account verification demanded (email-only vs phone vs full ID).
- [ ] Logging posture in ToS/AUP (traffic logs? NetFlow retention?).
- [ ] Warrant canary / transparency report: present or absent (absent is
  data, not neutral).

## 4. Potential truth (max-usage approach)
- [ ] Disk/RAM headroom for services beyond headscale (compare: netcup
  G12.5 64 GB SSD vs UpCloud Starter 10 GB — disk is the ceiling).
- [ ] Snapshots/backups: included, priced, or DIY-only.
- [ ] API + firewall + IPv6 roadmap (does the box grow with you?).
- [ ] Support tier for unmanaged VPS (self-supported = you are the NOC).

## 5. Kill criteria (any one = walk away)
- Shared/NAT IPv4. Forced L7 proxy or CDN in front. Renewal >2x intro
  without consent. No root. ToS banning "VPN/proxy" workloads.

## Filing
Paste the verified values as a dated block into
`odd/tasks/haproxy-vps-edge.md` Log (parallel session owns that file),
then pay. The receipt (plan, term, renewal date, renewal price) goes in
the same Log entry — never the payment credential.
