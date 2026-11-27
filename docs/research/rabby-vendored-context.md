# Rabby vendored context — custody, receiver and OWS boundary

Date: 2026-11-24. Scope: curated documentation for T2–T3 of
`odd/tasks/rabby-agentic-skill.md` (S1–S4). Lane L2–L3: skill, research and
registration only. No ADR, no code, no mainnet action, no secret values.

## Answers carried into the skill

| Spec | Curated answer |
| --- | --- |
| S1 | Rabby and Ravi are the same app in this project. `Rabby` as a trigger loads `.agents/skills/rabby/SKILL.md`; the phone is the custody layer and Waydroid holds no keys. |
| S2 | "Copy" on a receiving screen yields the public address string; the receiving QR encodes the same destination (possibly as a payment URI). Both are safe to share. Official docs are sparse on exact UI wording. |
| S3 | `receiver` is a public EVM address used as the settlement destination. MercadoPago is only an analogy for "where money arrives"; it is not an alias, username, identity claim or secret. |
| S4 | OWS CLI `--wallet` names an OWS vault wallet, not Rabby. Rabby may be human approval/custody and may supply a public receiver, but importing a Rabby seed into OWS is not authorized. |

## External source table

Retrieved **2026-11-24** by the delegated scout pass recorded in the task Log.
The writer did not re-fetch pages or capture hashes; entry URLs are pointers,
not immutable snapshots. Verify exact labels in the app before quoting them.

| Source | URL | Retrieved | Used for | Caveat |
| --- | --- | --- | --- | --- |
| Rabby official docs | https://docs.rabby.io/ | 2026-11-24 | Create/import, offline backup, network addition, dApp approval and phishing warnings | Entry URL only; deep page paths not preserved in handoff. |
| Rabby official site | https://rabby.io/ | 2026-11-24 | Product identity, Rabby Mobile naming | Entry URL only; no app version pin. |
| Base network info | https://docs.base.org/base-chain/tools/network-information | 2026-11-24 | Chain IDs: Base `8453`, Base Sepolia `84532` | Cross-checked with local guide; no live re-fetch in this slice. |

Full caveat list and local source inventory:
`.agents/skills/rabby/references/sources.md`.

## Local doctrine (authoritative here)

| Path | Claim used |
| --- | --- |
| `docs/guides/x402-payment-workflow.md` | Receiver lives in facilitator config; public address is not a secret; Rabby Mobile steps; caps 1 USDC/tx and 5 USDC/day; OWS CLI surface. |
| `docs/personal/personal-finance-infra.md` | Phone integration is the custody layer; OWS proposes and phone disposes above cap; Waydroid never holds keys. |
| `docs/research/x402-ows-integration.md` | Older architecture research; `ows_pay::pay()` and some service choices are not verified locally and must not be restated as fact. |
| `docs/conventions/ubiquitous-language.md` | Checked 2026-11-24: Rabby/Ravi are not canonical terms yet. |
| `odd/tasks/rabby-agentic-skill.md` | Task context, source findings and the Rabby/Ravi equivalence. |

## Decisions encoded, not invented upstream

- Rabby = Ravi is a project-local naming decision; the skill carries both triggers.
- Public address and receiving QR are shareable configuration/destination data; seed, mnemonic and private key never leave the offline human backup.
- Receiver is a destination address, not a MercadoPago-style alias. The current x402 testnet receiver is a derived disposable address, not the operator's Rabby account.
- OWS wallet names and Rabby accounts are separate domains. No seed import, no `Rabby` string as `--wallet`, no mainnet payment without a named human decision.

## Explicit unknowns

- **Copy/QR wording:** official documentation is sparse; the "same public destination" explanation is a local operating interpretation, not a quoted upstream promise. QR may be a raw address or a payment URI; decode and verify in-app.
- **Vocabulary:** Rabby/Ravi are not yet entries in `docs/conventions/ubiquitous-language.md`; no canonical term was invented in this slice.
- **Source pins:** no deep URLs, page hashes or app version were captured; external links are entry points only.
- **OWS enforcement:** caps are agent-side preflight in `agent-x402`; a matching OWS policy must exist before real funds move. Rust `ows-pay` remains unverified; no HTTP API is documented.
- **ADR:** no ADR was added here. ADR-135 supersession questions remain T4 (parent-owned); `docs/adr/` was untouched.
- **Live claims:** no mainnet settlement, real receiver change, live approval or wallet seed was exercised or requested.

## Log

- 2026-11-24: T2–T3 authored from the scout Log and local finance/OWS doctrine; no network re-fetch, no ADR, no secret value.
