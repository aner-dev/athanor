# Finance custody and x402 next steps
Status: Active. Date: 2026-11-24 (last Status change).
Branch `docs/finance-custody-x402-next` based on `forgejo/main`.
Lane: L2-L3 local (docs/config evidence and dry-run only; no funds, no wallet seed, no live payment).
Risk: item 1 (money movement and custody decisions must stay human-owned).

## Specs

- **S1** "1: tengo rabby instalada, ahora hago el workflow mobile para configurarla y crear la cuenta."
- **S2** "2: ¿Cómo podemos definir receber y límites? No entiendo bien a qué te referís. Y quiero entender que requiere esa implementación así la ejecutamos ahora mismo."
- **S3** "2: verifiquemos esa ingeracion con API de OWS, podemos? es 100% free y viable?"
- **S4** "3: lee 'agentic contador harness' en sysadmin y pkm y homelab y engram, hice algo de eso."
- **S5** "4: waydroid xorg creo que es mejor post-arch linux install switch."

## Tasks

- T1 (S3) — Verify installed OWS CLI/SDK surface with read-only commands: CLI version, `pay`, `policy`, `key`, `wallet`, `config`; document that no HTTP API/Rust `ows-pay` API is verified. Route: parent inline. Status: done. Commit: pending.
- T2 (S2,S3) — Define the concrete meaning of receiver and limits: receiver lives in facilitator config; limits live in agent policy (minor units) and OWS policy; prepare a dry-run policy fixture with disposable testnet values only. Route: parent inline. Status: done. Commit: pending.
- T3 (S1) — Document the Rabby Mobile workflow as a human gate: account creation, offline seed backup, Base Sepolia network, policy-capped amounts only; no keys in chat/cluster/git. Route: parent inline. Status: done. Commit: pending.
- T4 (S4) — Reconcile the agentic contador harness across sysadmin, PKM, homelab and Engram; record that Engram 2232/2204/2267 is the authoritative finding and what remains open. Route: parent inline. Status: done. Commit: pending.
- T5 (S5) — Record the decision to defer Waydroid/Xorg until after the Arch/Omarchy switch and re-verification; no host changes now. Route: parent inline. Status: done. Commit: pending.
- T6 (S1-S5) — Run scoped checks, PR and merge. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "1: tengo rabby instalada, ahora hago el workflow mobile para configurarla y crear la cuenta. 2: ¿Cómo podemos definir receber y límites? No entiendo bien a qué te referís. Y quiero entender que requiere esa implementación así la ejecutamos ahora mismo. 2: verifiquemos esa ingeracion con API de OWS, podemos? es 100% free y viable? 3: lee 'agentic contador harness' en sysadmin y pkm y homelab y engram, hice algo de eso. 4: waydroid xorg creo que es mejor post-arch linux install switch."
- L2 (execution evidence, 2026-11-24): OWS CLI 1.4.3 and `@open-wallet-standard/core@1.4.3` are installed locally; Python bindings are installed as module `ows` v1.4.2 but were not used for payment; no HTTP API and no verified Rust `ows-pay` API. Created `src/agent-x402/examples/testnet-policy.json` with 1 USDC per tx / 5 USDC per day caps and ran the default dry-run adapter with `AGENT_X402_VAULT_PATH=/var/tmp/agent-x402-next/vault`, `AGENT_X402_WALLET=dry-run-wallet`, `AGENT_X402_URL=https://api.example.test/data?page=1`, `AGENT_X402_AMOUNT=100000`, `AGENT_X402_NETWORK=eip155:84532`, `AGENT_X402_ASSET=USDC`: `status=dry_run`, `tx_hash=dry-run:9b2173833d20e915`, two JSONL audit records (`pending` + `dry_run`), no funds moved. Documented receiver/signer/payer separation, Rabby Mobile human workflow, OWS cost boundaries, contador harness reconciliation and Waydroid/Xorg deferral.
