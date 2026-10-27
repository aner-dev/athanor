# Pulumi — curated agent-boundary notes (pre-switch research stub)

Status: orientation only. No action until the switch decision. Tofu stays capped
at import-only (`tofu/cloudflare`), no new tofu investment.

## Why Pulumi matters for agent workflows

- **Automation API** (`@pulumi/pulumi/automation` / Go SDK): preview/refresh/up/destroy
  in-process with structured events — the agent-native interface (no CLI scraping).
- **ESC (Environments, Secrets, Config)**: centralized secrets/config with versioned
  environments; replaces the SOPS+Teller pattern this repo uses today.
- **`pulumi preview --json`**: machine-readable diff for the agent→human review gate
  (same role as `tofu plan -json -detailed-exitcode`).
- **Policy Packs (CrossGuard)**: codified guardrails (e.g. "no tunnel recreate",
  "prevent_destroy everywhere") enforced at preview — bakes today's stop-lines into code.
- **State**: Pulumi Cloud (SaaS) vs self-managed backends (S3/R2, Azure, GCS, local).
  Decision needed pre-pilot: SaaS = new external dependency; self-managed = fits homelab.

## Secrets posture (vs today)

Today: Vault (OpenBao) + ESO + SOPS + Teller; agents never see values.
With ESC: Pulumi becomes a second secrets plane — decide source-of-truth
(Vault stays? ESC fronts Vault via dynamic providers?) BEFORE migrating anything.

## Pre-pilot research questions (for the switch slice)

1. ESC ↔ OpenBao integration path (dynamic secrets? pull-through?).
2. Self-managed R2/S3 backend for state (fits 4-bucket taxonomy, ADR-047?) vs Pulumi Cloud.
3. Automation API pilot: one non-prod stack, preview-only, human-gated up.
4. Policy Pack encoding today's ROJO list (token issuance, apply, DNS/tunnel mutation).
5. Migration order: greenfield stacks first; Cloudflare control-plane after 200 + tofu no-op proven.

## Pointers

- Mem topic `iac-agent-boundary` (green/yellow/red policy, tofu machine contract).
- `docs/guides/cloudflare-api-tokens.md` (token recipes, still valid post-switch).
- `odd/tasks/cloudflare-gitops.md` (import-only slice; portable IDs, no tofu lock-in).
