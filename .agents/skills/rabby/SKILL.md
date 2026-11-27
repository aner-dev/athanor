---
name: rabby
description: "Trigger: Rabby, Ravi, Rabby Mobile, receiver, QR code, copy address, dApp approval, Base, Base Sepolia, OWS. Curated custody, receiver and OWS-boundary guidance; never collect secrets."
license: Apache-2.0
metadata:
  author: athanor-homelab
  version: "1.0"
---

## Activation Contract

Load for Rabby/Ravi (same app), receiver/QR/copy address, Base/Base Sepolia, dApp approval and OWS-with-phone work. Read one reference first.

## Hard Rules

- Rabby/Ravi = one app here; phone is custody, Waydroid has no keys.
- Never ask/paste/export/store/repeat seed, mnemonic or private key, even as an example. Stop; backup stays offline.
- Public `0x` + 40-hex address and QR are safe to share; the secret is not.
- `receiver`: public destination address, MercadoPago-like only for "where funds arrive" — not an alias/account name.
- OWS `--wallet` = OWS vault wallet name, not Rabby. Rabby seed import into OWS: NOT AUTHORIZED.

## Decision Gates

| Need | Route |
| --- | --- |
| Setup, backup, dApp approval | `references/mobile-setup.md` |
| Copy/QR, receiver | `references/address-and-qr.md` |
| OWS CLI/SDK, caps | `references/ows-boundary.md`; dry-run only |
| Sources | `references/sources.md`; no inference |
| Mainnet, seed movement, real pay | Stop; human gate |

## Execution Steps

1. Name fork: custody, receiver, or OWS signer; never mix them.
2. Load one reference; use Base `8453` / Base Sepolia `84532` if relevant.
3. Copy/QR: same public destination; human verifies prefix/suffix in-app.
4. OWS: vault wallet name, caps 1 USDC/tx and 5 USDC/day; Rabby only approval/receiver.
5. Stop on secret, seed import, mainnet or unapproved payment.

## Output Contract

Return fork, owner, public/secret line, chain IDs if relevant, reference, gates. Seed import, mainnet funds, unapproved payments: NOT AUTHORIZED.

## References

- `references/mobile-setup.md` — setup/backup/Base/dApp.
- `references/address-and-qr.md` — copy/QR, shape, receiver.
- `references/ows-boundary.md` — CLI/caps/role.
- `references/sources.md` — URLs/date/caveats.
