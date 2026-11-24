# X402 testnet closeout
Status: Active. Date: 2026-11-24 (last Status change).
Branch `feat/x402-testnet-closeout` based on `forgejo/main`.
Lane: live (post-merge single-writer; secret ceremony and testnet verification).
Risk: item 2 (credentials, signer key, registry pull secret and secret injection).

## Specs

- **S1** "Parece tener bastante información para un ODD que empiece a ejecutar todos esos gaps que faltan el X402 Tap."
- **S2** "Podés planearlo y avanzar, ya que te autorizo y te desbloqueo de todo."
- **S3** "Ejecutar Secrets Management, Tayload, Injection, etc."
- **S4** The execution must not print, log or persist secret values, and must not use a real wallet seed or mainnet funds.
- **S5** Testnet closeout needs FORMA contract entry, OpenBao payload, ESO sync, image pull secret, canonical registry endpoint, receiver/RPC config and live health proof.
- **S6** ADR numbering collision and stale worktree doctrine must be resolved against `forgejo/main` before any write or live action.
- **S7** Implement `agent-x402`: an outbound payment client that reads OWS policy/vault inputs, enforces spending limits and writes a JSONL audit record; no real wallet seed or mainnet funds.
- **S8** Implement a small `x402-axum` protected demo API that returns 402 before payment and 200 after settlement, with dynamic price and settle timing rules.
- **S9** Add reconciliation tooling and an operations runbook covering facilitator restart, RPC failover, signer rotation, payout audit and testnet-only verification.

## Tasks

- T1 (S1,S6) — Reconcile base and stale state: verify `forgejo/main`, list untracked app files from old worktree, resolve ADR-096 collision by renumbering only if required, and identify exact files to migrate. Route: parent inline. Status: done. Commit: pending.
- T2 (S5,S3) — Prepare FORMA-only contract proposal for `k8s/finance-hub/x402-facilitator-testnet`, run brokered `contract:ceremony --dry-run`, then approved ceremony and `bao:converge`/audit with values supplied only via stdin. Route: parent inline under authorized ceremony. Status: done. Commit: pending.
- T3 (S3,S4,S5) — Generate a dedicated disposable testnet signer key without printing it, seed OpenBao payload with signer + RPC, create ESO target and registry pull secret via the contract path. Route: parent inline. Status: done. Commit: pending.
- T4 (S5,S6) — Migrate and correct manifests: canonical registry, imagePullSecrets, ESO refs, RPC/receiver config, kustomization wiring, CNP comment; exclude binaries and stale doctrine. Route: parent inline. Status: done. Commit: pending.
- T5 (S5) — Live verification gate after merge: ESO Ready, pod Running, `/api/health`, `/api/supported`, CNP, metrics and no secret values. Route: parent inline post-merge single-writer. Status: pending. Commit: pending.
- T6 (S1-S6) — Document outcome, update tracker/skills if needed, independent verifier for Risk item 2, PR and merge. Route: parent inline. Status: pending. Commit: pending.
- T7 (S7) — Implement `src/agent-x402/` with OWS vault/policy adapter, max-value/daily-limit gates, JSONL audit output and focused tests. Route: writer worker. Status: done. Commit: pending.
- T8 (S8) — Implement `src/premium-api/` with `x402-axum`, dynamic pricing callback, settle-before/after rules and integration test shape. Route: writer worker. Status: done. Commit: pending.
- T9 (S9) — Add reconciliation CLI/script and `docs/guides/x402-operations.md` with testnet-only procedures. Route: parent inline. Status: done. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "Parece tener bastante información para un ODD que empiece a ejecutar todos esos gaps que faltan el X402 Tap. Podés planearlo y avanzar, ya que te autorizo y te desbloqueo de todo. Ejecutar Secrets Management, Tayload, Injection, etc."
- L2 (scope, 2026-11-24): "todos los gaps" includes the original plan's T2-T4: `agent-x402`, protected demo API and reconciliation/runbook. User authorized all human gates; wallet/download/mainnet purchase remain outside because no real funds or seed are used.
- L3 (execution evidence, 2026-11-24): copied app/source/research/ODD docs from the stale worktree; excluded binary, `target/`, ADR-096 collision and stale contract path. Two FORMA proposals were dry-run, approved and executed through `contract:ceremony`; both converge/validate/audit runs ended with 0 errors. A disposable Base Sepolia signer was generated and derived to a public address; its value, RPC value and registry credential were staged only under `/tmp`, written via ceremony map/stdin, and the temporary files were shredded. Manifest validation PASS: contract gate, kustomize 288/0, kubeconform 288 overlays/0 invalid, plan checks, vocabulary, TIL index and ADR checks. Worker T8 produced 6 passing tests for `src/premium-api`; worker T7 produced 2 lib + 5 integration passing tests for `src/agent-x402`, plus a redaction probe and an expected `ows-pay` guard failure. A parent-level combined `cargo test` command timed out after 60 s and is reported as TIMEOUT, not PASS. Scoped doc-link check has 7 pre-existing dead links in `docs/research/INDEX.md`; no new link from this slice was dead.
- L4 (verification fix, 2026-11-24): independent verifier returned NO-GO for two change-caused gaps: the CNP selected `x402-facilitator` while the workload identity is `x402-facilitator-testnet`, and the runbook lacked a payout-audit procedure. Fixed by pinning `extraSelectorLabels`, aligning CNP, adding the payout audit section and adding `tests/scripts/test-x402-testnet-wiring.sh` (PASS). The combined `cargo test` timeout and intermittent Jellyfin ConfigMap kubeconform error remain reported honestly; the latter was green on a prior identical source state and is unrelated to this slice.
