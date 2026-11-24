# Rabby vendored sources and caveats

Retrieval date: **2026-11-24**, from the delegated scout pass recorded in
`odd/tasks/rabby-agentic-skill.md`. No live re-fetch, page hash or version pin
was produced by the writer slice; these are curated entry pointers, not frozen
snapshots. Re-verify before quoting exact UI labels or deep-page wording.

## External sources

| Source | URL | Retrieved | Used for | Caveat |
| --- | --- | --- | --- | --- |
| Rabby official documentation | https://docs.rabby.io/ | 2026-11-24 (scout) | Create/import, offline backup, adding networks, dApp approval and security warnings | Entry URL only; deep page paths were not preserved. Treat UI steps as version-dependent. |
| Rabby official site | https://rabby.io/ | 2026-11-24 (scout) | Product identity and Rabby Mobile naming | Entry URL only; no app version pin. |
| Base network information | https://docs.base.org/base-chain/tools/network-information | 2026-11-24 (scout) | Chain IDs `8453` and `84532` | Cross-checked against local guide; no live re-fetch in this slice. |

## Local sources (authoritative for this repo)

| Path | What it supplies |
| --- | --- |
| `docs/guides/x402-payment-workflow.md` | Receiver config, public/secret split, Rabby Mobile steps, caps, measured OWS CLI surface |
| `docs/personal/personal-finance-infra.md` | Phone is custody; Waydroid holds no keys; OWS proposes, phone disposes |
| `docs/research/x402-ows-integration.md` | Older architecture research; several claims are explicitly unverified locally |
| `docs/conventions/ubiquitous-language.md` | Checked 2026-11-24: Rabby/Ravi are **not** registered canonical terms yet |
| `odd/tasks/rabby-agentic-skill.md` | Task S1–S4 context and scout Log entry |

## Caveats carried into answers

- Copy-string and receiving-QR semantics are thinly documented upstream; the "same public destination" explanation is a local operating interpretation.
- "Rabby = Ravi" and the MercadoPago comparison are project-local decisions, not upstream terminology.
- No seed, mnemonic, private key or live secret value is vendored in these references.
- External URLs are out of scope for the doc-link checker; local paths are checked offline.
