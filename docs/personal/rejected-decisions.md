# Rejected decisions register

Purpose: future agents (and future me) correct course without re-litigating.
Each entry: verdict, reason, and the EXACT evidence that would overturn it.
No entry is overturned by enthusiasm — only by its stated evidence.

## Payments & monetization

- **R1 — Stripe + TakeCard as receiving rail: NO.** A card doesn't create an
  account; Stripe pays entities in supported countries. TakeCard = spending
  tool, unrelated to getting paid. Overturn: none possible (structural).
- **R2 — Takenos as payment prerequisite: NO.** KYC-before-pay kills
  conversion and poisons educator trust; referral pays ~USD 10–20 vs USD 49/mo
  members. Takenos lives as affiliate CONTENT only. Overturn: none (funnel math).
- **R3 — Udemy as strategy: NO.** Avg instructor <USD 3k/yr, shrinking
  rev-share; distribution lottery. Overturn: bringing 50k+ subs to the table
  (then it's a channel, not a strategy).
- **R4 — Hyperswitch for creator payments: NO.** Orchestrator ≠ processor ≠
  MoR; needs own processor accounts (AR-blocked anyway); no tax handling;
  self-host = PCI DSS scope. Overturn: enterprise volume needing
  multi-acquirer routing (different business entirely).
- **R5 — Self-hosted LMS as v1: NO.** Payments+auth+video+DRM = operating a
  school. Rent post-G3. Overturn: D2 overturn with new evidence (see ODD).
- **R6 — Paid classroom before audience: NO.** USD 99/mo for an empty room;
  early payers churn on silence. Free watering hole (WhatsApp/Telegram/
  Discord) from video #1: YES. Overturn: G3 trips (200 waitlist / "take my
  money"), then P3 evaluates rented rooms.
- **R7 — Sponsors-first: NO.** Sponsors are a topping (meaningful ~50k+ subs),
  never the business. Recurring (MRR) > one-shot, always. Overturn: none —
  ordering principle.
- **R8 — US entity now (Atlas/doola for Stripe): DEFERRED, default NO.**
  ~USD 500–1000/yr + filings to save ~5–10% MoR cut; not worth it at P3
  volumes. Overturn: a P3 platform REQUIRES Stripe (gate, not date).

## Crypto & custody

- **R9 — Own wallet custody / black-box signer: NO.** `~/.ows/bin/ows` is an
  unauditable compiled binary adjacent to key material: abort that pattern.
  Custody goes to audited OSS (Rabby, BTCPay); custom code stays in the
  POLICY layer (auditable Python like `policy-value-cap`), never in signing.
  Never roll your own crypto. Overturn: formal audit + reproducible builds +
  a reason custody can't be delegated (none exists today).
- **R10 — Keys in Waydroid: NO.** Emulator = untrusted for custody; a key in
  two places is compromised by the weaker one. View-only there. Overturn: none.
- **R11 — Full archival Bitcoin node: NO.** Pruned suffices for receiving;
  chain data is re-downloadable bulk, not precious state. Overturn: serving
  SPV clients / research needing full history (different project).

## Infrastructure & hosting

- **R13 — Paid edge VPS before revenue: NO (Cloudflare free tier decided).**
  Decided 2026-11-01. Tunnel + Porkbun (~$15/yr sunk) covers two static
  sites + headscale; CF free adds DDoS/WAF/global edge at $0 (verified:
  "free on every Cloudflare plan", developers.cloudflare.com/tunnel).
  A VPS buys nothing needed today: static KBs need no compute, edge cache
  makes origin location irrelevant, DERP rides 443 (covered). Price check
  same date: Hetzner CX22 discontinued (CX23 €5.99/mo +VAT, two 2026 hikes);
  1984 VPS entry $6–9.66/mo (NOT the $4.49 shared/promo figure in the
  DeepSeek list — stale); AnonPort ~$7.50/mo; Njalla ~€15/mo. Privacy-VPS
  premium (2–4x) buys identity dissociation, which contradicts personal-brand
  building (name/face/WHOIS-public domain = attribution wanted). Hiring
  signal: no recruiter cares where you host; the home-homelab edge IS the
  differentiator — a rented VPS dilutes it. Real cost at $0 income is not
  the fee but hardening/update/monitoring hours, better spent on vehicles
  #1–#2 (role + audience). Overturn (any): (a) salary/MRR covering it 10x;
  (b) a measured CF limit that bites (ToS, non-HTTP port); (c) measured
  LATAM latency the edge doesn't fix; (d) own-IP reputation needed for
  post-G3 classroom.
- **R14 — In-cluster reverse proxy as Cloudflare replacement: NO.**
  Decided 2026-11-01. Ingress has three layers: (1) DNS name→IP, (2) L7
  Host→backend routing, (3) last-mile internet→home. Layer 2 is already
  healthy (Cilium Envoy Gateway + HTTPRoutes); Traefik/Caddy/more Cilium
  add surface with zero new capability. Layer 3 is the only broken one
  (residential NAT/CGNAT, no inbound public IP — portfolio L22) and no
  DNS record or in-cluster proxy fixes it: deSEC pointing at an
  unreachable IP delivers zero packets; DERP relays authenticated tailnet
  nodes only, never anonymous visitors. The only viable CF-free shape is
  a public-IP VPS frontend + persistent home tunnel (WireGuard/frp) —
  i.e. the R13 VPS with different storytelling, same negative ROI.
  Overturn: public inbound IP at home (then plain A records + direct LE),
  or a measured CF limit forcing exit (see R13 triggers).
- **R15 — deSEC parked for the VPS scenario, not dropped: NO action today.**
  Decided 2026-11-25. The writing stack (ddns-updater CronJob + ddns-gost +
  contract payload) was retired in PR #976: the live zone is Cloudflare and
  ingress is 100% tunnel, so the deSEC zone it updated was a shadow nobody
  queries. The account + API token stay parked in OpenBao
  (`k8s/ddns-updater/ddns-updater`, converge is additive-only so nothing
  deletes it) at €0 carrying cost. deSEC's role revives ONLY if an
  R13/R14 overturn trigger fires (VPS with public IP): then (1) move NS to
  deSEC, (2) A records at the static VPS IP (no DDNS needed — static means
  static), (3) enroll the VPS in the headscale tailnet + reverse-proxy to
  the Gateway, (4) switch cert-manager DNS-01 off Cloudflare, (5) retire
  the tunnel hostnames. Overturn: any R13/R14 trigger.

## Security history

- **R12 — BFG history purge for Mar-2026 key exposure: NO.** Keys verified
  dead cluster-wide (4 certs × 310 values, 0 matches); exposure historical;
  purge rewrites public history for nothing. Rotate-if-live was the gate and
  it came back negative. Overturn: a swept-live match (re-run sweep first).

## Related

Full reasoning: `docs/personal/creator-payments.md`,
`docs/personal/personal-finance-infra.md`, `philosophy-of-work-and-money.md`.
Gates G1–G3: `odd/tasks/personal-site.md`.
