# X402 operations — testnet only

Scope: Base Sepolia (`eip155:84532`) and the `finance-hub/x402-facilitator-testnet` workload. This runbook does not authorize mainnet USDC, real wallet seeds or external payments.

## Components

| Component | Surface | Secret source |
| --- | --- | --- |
| Facilitator | `finance-hub/x402-facilitator-testnet` | `x402-facilitator-testnet-secrets` via ESO |
| Registry pull | `imagePullSecrets` on the facilitator pod | `x402-facilitator-testnet-config` via ESO |
| Demo protected API | `src/premium-api` crate | none; in-memory verifier only |
| Outbound client | `src/agent-x402` crate | OWS vault/policy metadata; dry-run adapter by default |

## Preflight

```sh
kubectl -n finance-hub get externalsecret x402-facilitator-testnet-secrets
kubectl -n finance-hub get externalsecret x402-facilitator-testnet-config
kubectl -n finance-hub get pod -l app.kubernetes.io/name=x402-facilitator-testnet
kubectl -n finance-hub logs deploy/x402-facilitator-testnet --tail=80
```

`READY=True` on both ExternalSecrets and `Running` on the pod are required before any payment probe. Never print the projected Secret.

## Health and settlement surface

```sh
kubectl -n finance-hub port-forward deploy/x402-facilitator-testnet 18080:8080
curl -fsS http://127.0.0.1:18080/health
curl -fsS http://127.0.0.1:18080/api/supported
curl -fsS http://127.0.0.1:18080/metrics | rg '^x402_'
```

The facilitator exposes `/metrics`, but this cluster does not have the
`monitoring.coreos.com/v1` CRDs. There is no ServiceMonitor, PrometheusRule or
Probe in this overlay; native scrape/alert objects are deferred until that plane
is installed. The hourly reconciler checks the endpoint directly.

Expected: chain `eip155:84532`, USDC `0x036CbD53842c5426634e7929541eC2318f3dCF7e`, receiver from the committed testnet config, and no real-funds claim.

## Restart and RPC failover

1. Restart only after recording the current image digest and ESO state.
2. `kubectl -n finance-hub rollout restart deploy/x402-facilitator-testnet`.
3. Wait for Ready and repeat health/supported/metrics probes.
4. RPC failover is config-driven in `apps/x402-facilitator/testnet/config.toml`; change the chain's `rpc_url` in a GitOps commit, never by live `kubectl edit`.
5. If `RPC_URL` env and ConfigMap disagree, ConfigMap wins in the current Rust code (`config.rs`); record that mismatch during review.

## Signer rotation

The signer is a disposable testnet key in the OpenBao record. Rotate with a scoped contract ceremony only; never paste the key into chat or a manifest. After rotation:

```sh
mise run bao:audit --live
kubectl -n finance-hub rollout restart deploy/x402-facilitator-testnet
```

Verify the pod becomes Ready and `/api/supported` still reports Base Sepolia only.

## Reconciliation

`scripts/x402-reconcile.sh` is a read-only reconciler: it checks ESO readiness, pod readiness, health, supported chains and metrics. It does **not** claim a `payments sync-all` CLI exists; that command is not implemented in the facilitator binary. Run it from a shell with `kubectl` access:

```sh
bash scripts/x402-reconcile.sh
```

The CronJob `apps/x402-facilitator/testnet/reconciliation-cronjob.yaml` runs the same probes hourly with `wget` and logs results. It performs no payments and writes no state.

## Audit records

`agent-x402` writes redacted JSONL: timestamp, url with query secrets removed, amount, network, tx hash and status. The daily limit is reconstructed from those records before a payment adapter is called. The dry-run adapter emits `dry-run:<digest>` transaction hashes and is the only default backend until a verified Rust `ows-pay` API is available.

## Payout audit

Payout audit reconciles the outbound client's redacted JSONL ledger with settlement proof. It never reads an OWS wallet file or private key.

1. Select the window (example: last 24 h) and read only audit fields:
   `jq -c 'select(.timestamp >= "2026-11-24T00:00:00Z") | {timestamp,url,amount,network,tx_hash,status}' <audit.jsonl>`.
2. For each terminal `status=settled` row, verify the transaction on the configured Base Sepolia RPC with `cast tx <tx_hash> --rpc-url https://sepolia.base.org`; compare payer amount and USDC receiver with the facilitator config.
3. Any `status=pending` older than the receipt timeout is a failed settlement: record the tx hash and alert the operator; do not retry automatically.
4. Sum successful amounts by network and compare with the OWS policy ledger before authorizing the next payment cycle.
5. Attach the filtered ledger and tx hashes to the incident/drill evidence; never paste secret query parameters from `url`.

## Explicit non-goals

- No mainnet USDC purchase or real gas funding.
- No browser-extension or mobile-wallet signing; the facilitator owns a dedicated disposable signer key.
- No reverse proxy/public exposure; the demo API is a source crate for tests unless a separate workload decision is made.
- No cluster-wide gost proxy; the existing Cilium `toFQDNs` caveat remains an observed gap for outbound RPC until a dedicated egress lane is approved.
