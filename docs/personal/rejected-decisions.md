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

## Security history

- **R12 — BFG history purge for Mar-2026 key exposure: NO.** Keys verified
  dead cluster-wide (4 certs × 310 values, 0 matches); exposure historical;
  purge rewrites public history for nothing. Rotate-if-live was the gate and
  it came back negative. Overturn: a swept-live match (re-run sweep first).

## Related

Full reasoning: `docs/personal/creator-payments.md`,
`docs/personal/personal-finance-infra.md`, `philosophy-of-work-and-money.md`.
Gates G1–G3: `odd/tasks/personal-site.md`.
