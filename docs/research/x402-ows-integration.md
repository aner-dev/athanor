# x402 + OWS Integration — Deep Analysis & Execution Plan

**Date:** 2026-01-16
**Status:** Research complete — ready for ODD implementation
**Tags:** x402, ows, ows-pay, facilitator, rust, k8s, gitops, personal-finance

---

## Executive Summary

**x402 is production-ready** and integrates natively with your existing OWS deployment via the `ows-pay` crate. The integration enables:

| Capability | Implementation |
|------------|----------------|
| **Outbound payments** (agents paying APIs) | `ows_pay::pay()` — one-liner, handles 402→sign→retry automatically |
| **Inbound monetization** (your APIs charging) | `x402-axum` middleware — drop-in Tower layer for Axum |
| **Facilitator** (verify/settle) | Self-hosted `x402-facilitator-local` (Rust) or Fireblocks/CDP SaaS |
| **Wallet signing** | OWS vault + `ows-pay` EIP-3009 signer (USDC on Base/Polygon/Arbitrum) |
| **Policy enforcement** | OWS declarative policies (`max_value_per_tx`, `daily_spending_limit`) |

**No new crypto primitives needed** — your OWS vault already holds keys; `ows-pay` constructs EIP-712 `TransferWithAuthorization` signatures for USDC.

---

## Architecture Decision Matrix

### Facilitator Choice

| Option | Sovereignty | Operational Cost | Complexity | Recommendation |
|--------|-------------|------------------|------------|----------------|
| **Fireblocks x402-facilitator** (TypeScript, SQLite/Postgres) | Medium (Fireblocks custody) | Low (managed) | Medium | If you already use Fireblocks |
| **Coinbase CDP Facilitator** (SaaS) | Low (Coinbase custody) | Pay-per-use | Lowest | Fastest to start |
| **x402-facilitator-local** (Rust, Axum, your RPC) | **Full** (your keys, your RPC) | Self-hosted | Medium | **Recommended for homelab** |
| **Custom facilitator** | Full | High | High | Only if special needs |

**Decision: Self-host `x402-facilitator-local`** on your cluster:
- Runs as a standard K8s workload (HelmRelease + Kustomize)
- Uses your existing RPC endpoints (Alchemy/QuickNode/local)
- Settles USDC via `eip-3009` (native USDC) or `permit2` (any ERC-20)
- Integrates with your Cilium CNP, SOPS secrets, VictoriaMetrics observability

### Network Selection

| Network | USDC Contract | Chain ID | RPC Strategy |
|---------|---------------|----------|--------------|
| **Base** (mainnet) | `0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913` | 8453 | Alchemy/QuickNode |
| **Polygon** | `0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174` | 137 | Your existing ROZO RPC |
| **Arbitrum** | `0xaf88d065e77c8cC2239327C5EDb3A432268e5831` | 42161 | Optional |

**Start with Base mainnet** — native USDC, low fees, Coinbase CDP facilitator reference.

---

## Component Breakdown

### 1. Outbound: Agent Pays for x402-Gated Services

```rust
// src/agent-x402/src/main.rs
use ows_pay::{pay, WalletAccess};
use ows_lib::{Vault, Wallet};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    // Load vault from PVC (mounted at /home/ows/.ows)
    let vault = Vault::open("/home/ows/.ows")?;
    let wallet = vault.wallet("openrouter-treasury")?; // OWS wallet name

    // One call: handles 402 → sign → retry → settlement
    let result = pay(&wallet, "https://api.example.com/premium-data", "GET", None).await?;

    println!("Status: {}", result.status);
    println!("Body: {}", result.body);
    if let Some(payment) = result.payment {
        println!("Paid: {} {} on {}", payment.amount, payment.token, payment.network);
    }
    Ok(())
}
```

**OWS WalletAccess trait** — implemented by `ows_lib::Wallet`:
```rust
pub trait WalletAccess {
    fn supported_chains(&self) -> Vec<ChainType>;
    fn account(&self, network: &str) -> Result<Account, PayError>;
    fn sign_payload(&self, scheme: &str, network: &str, payload: &str) -> Result<String, PayError>;
}
```

### 2. Inbound: Monetize Your Own API Endpoints

```rust
// Your Axum app (e.g., apps/forgejo-runner, apps/coder, or new src/api)
use axum::{Router, routing::get};
use x402_axum::X402Middleware;
use x402_chain_eip155::V1Eip155Exact;
use x402_types::networks::USDC;
use alloy_primitives::address;

let x402 = X402Middleware::new("http://x402-facilitator.finance.svc:8080")
    .with_base_url("https://api.yourdomain.com".parse()?);

let app = Router::new()
    .route(
        "/v1/premium/generate",
        get(handler).layer(
            x402.with_price_tag(V1Eip155Exact::price_tag(
                address!("0xYourUSDCReceiverOnBase"),
                USDC::base_mainnet().parse("0.001")?, // $0.001 per call
            ))
        )
    );

async fn handler() -> impl IntoResponse {
    (StatusCode::OK, Json(json!({"result": "premium output"})))
}
```

### 3. Facilitator Deployment (x402-facilitator-local)

```rust
// facilitator/main.rs — runs as K8s Deployment
use x402_facilitator_local::{FacilitatorLocal, handlers};
use x402_types::chain::ChainRegistry;
use x402_types::scheme::{SchemeBlueprints, SchemeRegistry};
use x402_chain_eip155::{V2Eip155Exact};
use std::sync::Arc;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    // Chain config from SOPS secret (RPC URLs)
    let chain_registry = ChainRegistry::from_config(&chains_config).await?;

    let scheme_blueprints = SchemeBlueprints::new()
        .and_register(V2Eip155Exact); // Supports eip-3009 + permit2

    let scheme_registry = SchemeRegistry::build(
        chain_registry,
        scheme_blueprints,
        &schemes_config,
    );

    let facilitator = FacilitatorLocal::new(scheme_registry);
    let state = Arc::new(facilitator);

    let app = axum::Router::new()
        .merge(handlers::routes().with_state(state));

    let listener = tokio::net::TcpListener::bind("0.0.0.0:8080").await?;
    axum::serve(listener, app).await?;
    Ok(())
}
```

**Config (facilitator.json via SOPS):**
```json
{
  "chains": {
    "eip155:8453": {
      "rpc_url": "https://base-mainnet.g.alchemy.com/v2/${ALCHEMY_KEY}",
      "confirmations": 1
    }
  },
  "schemes": {
    "eip155:8453": {
      "exact": {
        "usdc_address": "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913",
        "receiver": "0xYourTreasuryAddress"
      }
    }
  }
}
```

---

## Integration Points with Your Homelab

### Existing Stack Leverage

| Your Component | x402 Role |
|----------------|-----------|
| **OWS Vault (PVC)** | Private keys for signing payments (outbound) |
| **OWS Policy Engine** | `max_value_per_tx`, `daily_spending_limit` per agent key |
| **SOPS + ESO** | Facilitator RPC keys, receiver addresses |
| **Cilium CNP** | Restrict facilitator egress to RPC endpoints only |
| **RustFS (S3)** | Audit logs of all settlements (JSONL) |
| **VictoriaMetrics** | Metrics: `x402_payments_total`, `x402_settlement_latency`, `x402_errors` |
| **Flux/GitOps** | All manifests in `apps/x402-facilitator/`, `apps/agent-x402/` |

### Namespace Structure

```
finance-hub/
├── apps/
│   ├── x402-facilitator/          # Facilitator deployment
│   │   ├── base/
│   │   │   ├── helm-release.yaml
│   │   │   ├── kustomization.yaml
│   │   │   ├── networking/
│   │   │   │   ├── cnp.yaml              # Egress to RPC only
│   │   │   │   ├── route-http.yaml       # Internal gRPC/HTTP
│   │   │   │   └── kustomization.yaml
│   │   │   ├── observability/
│   │   │   │   ├── alerts.yaml
│   │   │   │   ├── probe.yaml
│   │   │   │   ├── scrape-service.yaml
│   │   │   │   └── kustomization.yaml
│   │   │   ├── security/
│   │   │   │   ├── external-secret.yaml  # RPC keys, receiver addr
│   │   │   │   └── kustomization.yaml
│   │   │   └── repository-oci.yaml
│   │   └── production/
│   │       └── kustomization.yaml
│   ├── agent-x402/                # Outbound payment client (CronJob/Job)
│   └── premium-api/               # Your monetized API (example)
├── infrastructure/
│   └── controllers/extended/payments/
│       └── x402-facilitator-local/   # Facilitator Helm chart (if not upstream)
```

---

## Execution Plan (ODD Tasks)

### Phase 1: Facilitator Core (Foundation)

| Task | Description | Files | Effort |
|------|-------------|-------|--------|
| **T1.1** | Create `apps/x402-facilitator/base/` manifests | `helm-release.yaml`, `kustomization.yaml`, `cnp.yaml`, `route-http.yaml`, `external-secret.yaml`, `repository-oci.yaml` | 2h |
| **T1.2** | Write facilitator binary (`src/x402-facilitator/main.rs`) | Single Rust binary, Axum + x402-facilitator-local | 4h |
| **T1.3** | Build & push OCI image to Forgejo registry | `Dockerfile`, `mise` task, `podman build/push` | 1h |
| **T1.4** | Configure schemes (Base mainnet, USDC, eip-3009) | SOPS secret + ConfigMap | 1h |
| **T1.5** | Deploy & verify `/api/supported` returns Base + USDC | `curl` test, VictoriaMetrics scrape | 1h |

### Phase 2: Outbound Client (Agent Pays)

| Task | Description | Files | Effort |
|------|-------------|-------|--------|
| **T2.1** | Create `src/agent-x402/` crate | `Cargo.toml`, `main.rs`, `config.rs` | 2h |
| **T2.2** | Integrate OWS vault access (mount PVC) | Volume mount in Job/CronJob | 1h |
| **T2.3** | Implement policy-checked payment flow | Use OWS `ows_lib::policy_engine` before `ows_pay::pay` | 2h |
| **T2.4** | Add audit logging to RustFS | JSONL upload via `aws-sdk-s3` | 1h |
| **T2.5** | Test: pay for real x402 service (x402.org testnet) | End-to-end verification | 1h |

### Phase 3: Inbound Monetization (Your APIs)

| Task | Description | Files | Effort |
|------|-------------|-------|--------|
| **T3.1** | Add `x402-axum` middleware to one existing API | e.g., `apps/forgejo-runner` or new `src/premium-api` | 2h |
| **T3.2** | Configure dynamic pricing (tier-based) | `with_dynamic_price` callback | 1h |
| **T3.3** | Settlement timing decision (before/after) | `settle_before_execution` based on idempotency | 30m |
| **T3.4** | Test: curl without payment → 402 → with payment → 200 | Integration test | 1h |

### Phase 4: Observability & Hardening

| Task | Description | Files | Effort |
|------|-------------|-------|--------|
| **T4.1** | VictoriaMetrics rules: payment success rate, latency, errors | `prometheusrule.yaml` | 1h |
| **T4.2** | Alert on settlement failures (>5% in 5m) | `alert-rules.yaml` | 30m |
| **T4.3** | Reconciliation cron (facilitator boot + periodic) | `CronJob` + `x402 payments sync-all` | 1h |
| **T4.4** | Disaster runbook: facilitator down, RPC down, key rotation | `docs/guides/x402-operations.md` | 1h |

---

## Risk Assessment

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Facilitator RPC failure | Medium | High (payments stall) | Multi-RPC config, health checks, alerting |
| USDC depeg | Low | High | Monitor Circle reserves, fallback to `permit2` for other stables |
| OWS vault corruption | Low | Critical | Velero PVC backup + `ows backup` + off-site seed |
| Policy bypass (agent reads key file) | Medium | High | CNP isolation, file perms 600, no agent access to `keys/` |
| Facilitator key compromise | Low | Critical | Rotate receiver address, revoke API keys, audit logs |
| Chain reorg (settlement finality) | Low | Medium | 1 confirmation on Base, reconciler handles pending |

---

## Verification Checklist (Per Task)

- [ ] **L1** `kustomize build` passes (no yaml errors)
- [ ] **L2** `kubeconform` schema validation passes
- [ ] **L3** `cilium-cli` CNP dry-run allows required egress only
- [ ] **L4** `helm template` renders without secrets in values
- [ ] **L5** Deploy to cluster → `flux reconcile` → pods Ready
- [ ] **L6** Smoke test: `curl` facilitator `/api/supported` → correct chains
- [ ] **L7** Smoke test: `ows_pay::pay` against testnet → settlement on-chain
- [ ] **L8** Smoke test: protected endpoint returns 402 → pay → 200
- [ ] **L9** Metrics appear in VictoriaMetrics (`x402_*` series)
- [ ] **L10** Audit log appears in RustFS bucket

---

## Dependencies (Cargo.toml)

```toml
# facilitator
x402-facilitator-local = "0.12"
x402-types = "0.12"
x402-chain-eip155 = "0.12"
axum = "0.7"
tokio = { version = "1", features = ["full"] }
tracing = "0.1"
serde = { version = "1", features = ["derive"] }
serde_json = "1"
config = { version = "0.14", features = ["toml"] }

# agent-x402
ows-pay = "1.4"
ows-lib = "1.4"
ows-core = "1.4"
reqwest = { version = "0.12", features = ["json", "rustls-tls"] }
tokio = { version = "1", features = ["full"] }
aws-sdk-s3 = "1.0"  # for RustFS audit logs

# premium-api (monetized)
x402-axum = "2.0"
x402-chain-eip155 = "0.12"
x402-types = "0.12"
axum = "0.7"
```

---

## Next Steps

1. **Authorize** — confirm you want to proceed with ODD implementation
2. **Create feature document** — `odd/tasks/x402-finance-integration.md` with above tasks
3. **Start T1.1** — facilitator manifests (infrastructure as code first)
4. **Parallel** — facilitator binary + agent crate development

---

## References

- [x402 Specification v2](https://github.com/x402-foundation/x402/blob/main/specs/x402-specification-v2.md)
- [x402-rs GitHub](https://github.com/x402-rs/x402-rs/)
- [Fireblocks x402 Facilitator](https://github.com/fireblocks/x402-facilitator)
- [ows-pay crate](https://docs.rs/ows-pay/latest/ows_pay/)
- [x402-axum middleware](https://docs.rs/x402-axum/latest/x402_axum/)
- [OWS x402 examples](https://github.com/open-wallet-standard/core/tree/main/ows/examples)
