# Personal finance infra: BTCPay, Stripe, OWS, mobile doctrine

Reference. Verified 2026-11-01 against `~/.ows` (bin/policy engine,
agent-payout-rails, audit log; key material never printed, only structure).

## What OWS is (ground truth)

- `~/.ows/bin/ows`: compiled treasury/policy binary (agent payouts).
- `policies/agent-payout-rails.json`: allowed chains eip155:137 (Polygon) +
  eip155:56 (BSC), per-tx cap 1e18 smallest-unit, expiry 2027-12-31.
- `wallets/<uuid>.json`: scrypt-encrypted keystore + account list
  (EVM + non-EVM addresses). Status: in development, single wallet
  (`agent-treasury`), audit log shows rename/export/delete churn on 2026-10-24.
- `keys/` empty at read time.

Implication: OWS is the AUTOMATION treasury (policy-capped hot wallets for
agent payouts on cheap chains). It is NOT savings, NOT the creator checkout.
Every other piece below must respect that lane split.

## Lane split (doctrine)

| Lane | Holds | Max | Keys live in |
|---|---|---|---|
| OWS agent treasury | automation payouts only | policy cap/tx | cluster-adjacent keystore (encrypted) |
| Phone (Rabby) | hot signing, approvals | small hot amounts | secure enclave, never exported |
| Waydroid (Xorg) | convenience, view-only, mobile-only apps | ZERO keys | emulator = untrusted for custody |
| Cold / savings | everything else | — | outside this doc (hardware wallet, future) |

Rule: a key that lives in two places is compromised by the weaker one.
Phone is the hardware root of trust; Waydroid never holds signing keys.

## Rail inventory + boundary (scout S4, corrected live 2026-11-01)

Three rails, three chains — complementary, not competing:
- **OWS agent treasury** (Polygon + BSC, per-tx cap, exp 2027): automation
  payouts. Payer side; EVM-only policy.
- **x402 facilitator** (Rust, `feat-x402-finance-integration/src/`
  `x402-facilitator/`, Base mainnet eip-3009, live dev branch): server-side
  verify/receive for paid API requests.
- **BTCPay** (planned): Bitcoin/Lightning merchant invoices.

Boundary rule: BTC is OUTSIDE `agent-payout-rails` (EVM-only) — BTCPay's
 hot wallet bypasses the cap by construction. Either extend the policy with
 a BTC rule or keep BTCPay fully separate with its own cap story; decide at
 P1 kickoff, never silently. Secret lanes stay separate too (`k8s/ows/*` vs
 `k8s/btcpay/*`). Wallet layout drift noted: live is flat
 `wallets/<uuid>.json` (ows_version 2), skill doc shows nested layout —
 write runbooks from live files, not docs.

## BTCPay Server deployment plan (personal finances infra)

Role: receive creator payments in BTC/Lightning/USDT with 0% fees, on our
own cluster, as the crypto secondary rail from `creator-payments.md`.

- **P0 — validate in k3d loop** (house `k3d-local-dev`): BTCPay + NBXplorer +
  pruned/testnet node; prove invoice → webhook → wallet with play money.
- **P1 — mainnet, internal-only**: pruned Bitcoin node (chain data is
  re-downloadable bulk → dedicated disk/local-path, NOT replicated Longhorn;
  decide via `storage` skill), NBXplorer, xpub-only hot wallet (NEVER the
  seed on cluster), Cilium default-deny + namespace perimeter. Scout S1
  (2026-11-01) inventory: default stateful lane is standalone PVC on
  `longhorn-strict-local` (1 replica, strict-local, Retain — e.g.
  `apps/forgejo/base/storage/pvc.yaml:9`); local-path is the exception lane
  (`local-path-retain`, ntfy precedent) and the stated lane for
  re-downloadable bulk like pruned bitcoind. HARD GAP: no repo source states
  node disk total/free — P1 sizing needs LIVE measurement (`kubectl` node
  allocatable / Longhorn UI / `df -h`) before choosing 10GB vs 50GB prune
  target; also open: second physical disk vs OS-disk sharing, and backup
  posture for wallet-adjacent data on non-replicated local-path. Secrets per
  scout S3 (2026-11-01): xpubs are shareable config → plain git values;
  admin creds + wallet-adjacent secrets (passwords, API tokens, webhook
  HMACs, anything seed-derived) → ESO vehicle (`secrets/contract.yaml`
  payload at `k8s/<ns>/btcpay` + `ExternalSecret` per responsibility, atuin
  precedent `apps/atuin/base/security/external-secret.yaml:1-21`);
  closed `<app>-<responsibility>` naming or bounded allowlist entry;
  verify by effect only (Ready/SecretSynced + consumer handshake), never by
  reading `.data`. Open (blocks P1 manifest, not P0): namespace/app-name +
  responsibility split; xpub rotation class; SOPS-vs-ESO per chart inputs.
- **P2 — public invoice endpoint**: external-gateway HTTPRoute (portfolio
  mold) PLUS money amendments (scout S2, 2026-11-01) — the static-site mold
  does NOT cover payment surfaces as-is:
  - Threat sketch in the same PR per `website-exposure.md:30-35` rule 4
    (mandatory before any external-gateway route for a money app).
  - POST/webhook exemption: the edge Challenge rule (>100 req/10s/IP) must
    NOT front invoice POSTs/callbacks (Challenge breaks money flows); auth
    endpoints get their own strict rate-limit instead (mold has none —
    `cloudflare-edge-portfolio.md:25-33` deliberately OFF).
  - Egress allow-list beyond DNS (mold is deny-all): price feeds,
    mempool/RPC, SMTP, webhook callbacks — enumerated, never open.
  - Admin UI never on external-gateway (VPN/tailnet only — already rule).
  - `security.txt`, pinned digest, readOnlyRootFS, trivy+kubescape
    pre-exposure per `website-exposure.md:51-62`.
  - Open (blocks P2, not P0/P1): BTCPay state home (pending scout S1),
    webhook HMAC/rotation story, backup lane (pending S3).
- Diagram goes in `docs/diagrams/*.d2` per the D2 single-source rule; the
  workload itself goes through `workload-decision-review` at kickoff
  (storage class, secret vehicle, priority class, CNP lanes).

Non-goals: full archival node (pruned is enough for receiving), altcoin
casino (BTC + Lightning + USDT only per crypto rules), shared custody with
OWS automation funds.

## Stripe + TakeCard verdict (2026-11-01): no

- A card doesn't create an account. Stripe pays ACCOUNTS (business entity in
  a supported country), not cards — "feeding" the TakeCard (US Visa) changes
  nothing on the receiving side. TakeCard is for SPENDING dollars abroad,
  which already works and is unrelated to getting paid.
- The only real unlock is a US entity (Atlas/doola, ~USD 500 + yearly
  maintenance + US tax filings) → Stripe account → payouts to US bank
  (Wise/Mercury) → AR. Math: saves ~5–10% MoR cut on volume V; costs
  ~USD 500–1000/yr + compliance overhead. At P3 volumes (~USD 60k/yr) that's
  ~USD 3–6k saved vs ~USD 1k + headache. Defer: MoR until volume or a
  Stripe-only platform (Circle) forces the decision. Not now, not for Takenos.

## Mobile doctrine (Rabby / phone / Waydroid)

- Phone integration is not optional — it IS the custody layer. Pending:
  install Rabby Mobile, verify seed backup offline, connect ONLY policy-capped
  amounts. The phone signs; everything else proposes.
- Waydroid (Xorg): run mobile-only apps (banking, Takenos, 2FA) on desktop.
  View and approve there, sign on phone. If an app demands the key on the
  emulator, that app doesn't get the key — process workaround, not exception.
- OWS ↔ phone: OWS proposes capped payouts, phone (or policy engine alone
  under cap) disposes. Human approval above cap lives on phone, never in chat.

## Decided mechanics (2026-11-01, owner-delegated; WHY below each)

- **D1 — BTCPay gets its OWN policy-cap, separate file.** New
  `policies/btcpay-payout-rails.json` (sats units, lower cap, shorter
  expiry), enforced at the same engine, never by extending
  `agent-payout-rails`. WHY: isolation = separate fate. Different chain,
  different units (a 1e18 wei-unit cap is meaningless in sats), different
  money (customer funds deserve tighter caps than automation funds). A bug
  or loose edit in the OWS policy must never widen merchant-money limits.
  Owner instinct ("propio = isolation = safer") was correct; this is why.
- **D2 — Lightning in P2, not P1.** WHY: LND/CLN adds a second daemon +
  channel liquidity management (inbound/outbound, force-closes, watchtowers)
  + backup complexity (static channel backups) + on-chain footprint. P1
  proves secure on-chain receive (xpub, pruned node, ESO, CNP); Lightning is
  a UX/scale optimization that multiplies operational surface. Walk (P1)
  before run (P2). First receipts will be small/test — on-chain suffices.
- **D3 — x402 vs BTCPay: separate ledgers, reconcile at accounting.** WHY:
  different chains/assets (Base eip-3009 vs BTC) can't atomic-double-spend
  against each other; the real risk is accounting-level (one invoice paid via
  two rails), solved by single invoice-ID authority per rail + a future
  reconciliation report — not by merging rails. No action now; unified
  revenue reporting is a P3 accounting VIEW, never a rail merge.

## Resource asks (ESTIMATE — correct by live measurement), apps lane, rebuildability

No repo-wide resource budget table exists (only a ResourceQuota TIL fragment
+ `kustomize-overlays.md` capacity line) — so this table SEEDS one for the
finance lanes. All figures preliminary; P0/P1 must replace with measured.

| Workload | Phase | CPU/RAM ask (est) | Disk (est) | Lane |
|---|---|---|---|---|
| BTCPay + NBXplorer + pruned bitcoind | P1 | ~1 vCPU / 1–1.5GB | 10–50GB prune (measure node free first — S1 gap) | RECEIVING |
| LND or CLN | P2 | +0.5 vCPU / 200–500MB | +10GB channel/graph | RECEIVING (deferred) |
| Actual Budget | anytime (simplest) | negligible / 50–100MB | SQLite file, MBs | TRACKING |
| Rotki | P2 (when crypto flows) | moderate / 200–400MB | local encrypted DB | TRACKING (crypto+tax) |
| Firefly III | only if Actual outgrown | 3 containers + DB | PG/Maria volume | TRACKING (deferred) |

Apps verdict (2026-11-01): Actual first (1 container, envelope budgets,
Sunday-usable — personal value day one); Rotki at P2 (matches Monero-pending
+ BTCPay receipts; view-only tracking first, Monero node only at volume);
Firefly only on outgrow. TRACKING ≠ RECEIVING: no overlap with BTCPay.

Rebuildability contract (owner fear: system I can't rebuild): (1) everything
lands via GitOps — rebuild = re-apply from git, never snowflake SSH; (2)
D2 diagrams as-code stay current; (3) explain-back rule — no finance
workload merges until the owner can whiteboard it; (4) k3d disposable loops
are rebuild practice, not just validation.

Over-engineering check (2026-11-01): YES in parts — LND now, own LMS, full
node, US entity now would be. Containment = phase gates (G1–G3, P0→P2) +
this doc's DEFERRED list. Docs + scouts are cheap and reversible; code starts
at P0 testnets only. Anything heavy without a tripped gate is a finding,
not a plan.

## Cards on file (ledger — human-maintained)

| Card | Via | On file at | Since | Cap / note |
|---|---|---|---|---|
| TakeCard (VISA, USA) | Takenos | — (none yet) | — | Spending dollars abroad; NEVER the first card on any metered API without a T6-measured need + explicit quota-guard budget. Virtual/limited-cap preferred over the physical card for API files. |

Rule: adding a card to a metered API is a quota-guard budget decision (owning ODD + number), never a signup reflex. "Free tier with card" usually means auto-charge on overage — check overage behavior BEFORE filing, at T6 time, not now.

## Current decisions (2026-11-24)

- Rabby Mobile is installed; account creation and offline seed backup remain a human workflow. The phone is the custody layer; no seed, mnemonic or private key enters chat, git, Engram or the cluster.
- X402 testnet receiver remains the derived disposable address in the facilitator config until the operator supplies a public Rabby address. Receiver is a destination address, not a secret.
- Testnet caps are `max_value_per_tx=1000000` and `daily_spending_limit=5000000` USDC minor units (1 and 5 USDC). They are enforced by `agent-x402` before any adapter call; matching OWS policy must exist before real funds move.
- OWS integration is viable locally through CLI and Node SDK; Python bindings are installed as module `ows` but were not used for payment, and no HTTP API is documented. A Rust `ows-pay` API remains unverified, so `agent-x402` stays dry-run.
- Waydroid/Xorg is deferred until after the Arch/Omarchy switch and the Xorg-vs-Wayland contradiction is resolved. No host-level Waydroid work is authorized now.

## Open items (human)

1. Complete Rabby Mobile account creation and offline seed backup (pending, user).
2. Provide the public receiving address when a real testnet receiver change is desired.
3. Contadora AR before first crypto receipt (from crypto rules).
4. US entity: revisit only if P3 platform demands Stripe (gate, not date).
