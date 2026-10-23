# ADR-076: MCP Servers Policy — Flux-Operator-MCP Read-Only Only

## Status

Proposed

- **Date:** 2026-10-13
- **Deciders:** Aner
- **Technical Domain:** GitOps

## Context

A generic "DevOps MCP servers" proposal recommended adding community MCP servers
across every layer: generic Kubernetes (`Azure/mcp-kubernetes`, `StacklokLabs/mkp`),
CI (`github/mcp-server`), IaC (`hashicorp/mcp-terraform`), cloud provider MCPs
(AWS/GCP), and observability MCPs (prometheus/grafana, sentry/datadog).

Verified against this repository, that stack does not fit:

- `opencode.json` (project root) carries no `mcp.servers`; the effective harness is
  the global `~/.config/opencode/opencode.json` with `mcp.servers: codegraph
  (disabled) + engram`. Project agents are `__managed_by: gentle-ai/sdd` with
  `default_agent: gentle-orchestrator`.
- `mise.toml:26` already pins `flux-operator-mcp = "0.61.0"` (binary at
  `~/.local/share/mise/installs/flux-operator-mcp/0.61.0/flux-operator-mcp`),
  and `.agents/skills/gitops-knowledge/references/mcp-server.md` already defines
  the safe usage contract: `--read-only` for production, secrets masked by
  default, never assume `apiVersion`, never apply over Flux-managed resources
  without explicit request.
- `mise.lock` pins the same binary via
  `aqua:controlplaneio-fluxcd/flux-operator/flux-operator-mcp`.
- `KUBECONFIG` resolves to `/home/aner/.kube/config` with a single context
  `athanor` (verified `kubectl config get-contexts`, 2026-10-13).
- `flux-operator-mcp serve --help` confirms `--read-only` (disables write/delete)
  and `--mask-secrets` (default true).
- The local `opencode` CLI is `1.19.0` (mise) and does not accept
  `opencode mcp add --global` (prints help instead); `opencode mcp list` fails
  with `Database is not empty and has no session table` (CLI/service schema
  skew, unrelated to MCP config). Wiring therefore goes through the V2
  `mcp.servers` config shape (`type: local`, `command: [...]`,
  `environment: { KUBECONFIG: ... }`) per `https://opencode.ai/v2/docs/mcp-servers`.

Why the generic list is wrong here:

1. **GitOps SSOT.** ADR-014 binds "Tofu provisions, GitOps reconciles". A generic
   k8s MCP with `kubectl apply` (or a terraform MCP with apply) lets chat mutate
   the cluster behind Flux's back. `flux-operator-mcp` is the only candidate
   that understands `Kustomization/HelmRelease/ResourceSet`, `dependsOn` order,
   `suspend`, and refuses to overwrite Flux-managed resources without
   `overwrite: true` plus a revert warning.
2. **Secrets.** SOPS+Teller values must never reach chat. `flux-operator-mcp`
   masks secret data by default; generic k8s MCPs return full `Secret.data`
   and pod logs that routinely carry credentials.
3. **Fit.** This repo is Forgejo self-hosted (not GitHub), single-node homelab
   (no EKS/GKE/EC2), OpenTofu via `mise/tasks` (not chat-apply), and
   VictoriaMetrics/ntfy observability (not Datadog/Sentry). The GitHub, cloud,
   terraform-apply, and APM MCPs are dead weight with extra token burn
   (`TODO.md:13` already flags MCP token cost).
4. **Managed config.** The project `opencode.json` is harness-managed; hand
   edits risk overwrite. Machine-absolute paths (`/home/aner/...`,
   `/home/aner/.kube/config`) must not be committed to the repo. Personal wiring
   belongs in the global config; the repo records only the policy (this ADR).

## Decision

1. **Allowlist of one.** The only approved cluster MCP is `flux-operator-mcp`
   in `serve --read-only`, with `KUBECONFIG=/home/aner/.kube/config`, wired in
   the personal global `mcp.servers` (never committed with machine paths).
2. **Reject the generic DevOps MCP list.** No generic k8s MCP, no
   `github/mcp-server`, no terraform-apply MCP, no AWS/GCP MCPs, no
   prometheus/grafana/sentry/datadog MCPs in this phase.
3. **Keep the harness thin.** `engram` (memory) + `codegraph` (on demand) +
   `flux-operator-mcp --read-only` (cluster reads) is the full MCP surface.
4. **Revisit only on named triggers.** A new MCP needs a proven, recurring
   read-only use case with no CLI equivalent, secrets-safe output, and no
   GitOps bypass. Until then, `kubectl/flux/tofu` stay the mutation path under
   ODD + L1-L6 validation.
5. **Record, don't commit paths.** This ADR is the repo artifact; the live
   wiring lives outside the repo. `opencode mcp list` verification stays
   blocked until the CLI/service schema skew is resolved (recorded, not fixed
   here).

## Consequences

### Positive

- **SSOT holds:** chat can diagnose (`get_flux_instance`, inventory, logs,
  ordered reconcile) but cannot mutate behind Flux.
- **Secrets stay masked:** default `mask-secrets` aligns with the SOPS rule.
- **Portable repo:** no `/home/aner` paths committed; policy travels, wiring
  stays personal.
- **Token discipline:** one small MCP surface instead of five chatty ones.

### Negative / Trade-offs

- **Manual CLI gap:** `opencode mcp list` cannot verify connection today
  (`Database is not empty and has no session table`); trust rests on config
  JSON + binary smoke until the CLI skew is fixed.
- **Global, not per-project:** the server appears in every local project; the
  `athanor` kubeconfig is meaningless elsewhere. Accepted: the alternative
  (committing machine paths per project) is worse.
- **No NL metrics:** PromQL-by-chat stays out; dashboards + `kubectl` remain
  the metrics path.

## Related ADRs

- **Related:** [ADR-014](014-separation-of-infrastructure-provisioning-and-kubernetes-workloads.md) (Tofu provisions, GitOps reconciles), [ADR-032](032-flux-sops-secret-management-and-decryption-strategy.md) (SOPS secrets plane), [ADR-005](005-version-pining-with-mise.md) (mise pinning, covers `flux-operator-mcp`), [ADR-053](053-adr-lifecycle-standard.md), [ADR-055](055-adr-governance-standard.md) (lifecycle + governance for this record)

## References

- `mise.toml:26` — `flux-operator-mcp = "0.61.0"` pin
- `.agents/skills/gitops-knowledge/references/mcp-server.md:36-52` — `--read-only`, secret masking, Flux-managed guardrails
- `~/.config/opencode/opencode.json` — `mcp.servers.{codegraph,engram,flux-operator-mcp}` (personal, uncommitted)
- `https://opencode.ai/v2/docs/mcp-servers` — V2 `mcp.servers` shape (`type: local`, `command`, `environment`)
- `flux-operator-mcp serve --help` — `--read-only`, `--mask-secrets (default true)`, `--kubeconfig (default "/home/aner/.kube/config")`

## Amendment 2026-10-21 — `mcp-victoriametrics`: DEFERRED

**Verdict: deferred.** No `mcp-victoriametrics` server is added, and this
record is not superseded by it.

**Why.** The case for a VictoriaMetrics MCP server was re-examined while
the metrics plane was being repaired (ADR-091, ADR-092, ADR-093). Three
things it would need do not exist yet:

1. **No API surface worth wrapping.** vmagent's `/targets` and the
   rule/datasource APIs are plain HTTP+JSON, and the plane's own probes
   already reach them through the Kubernetes API server proxy
   (`kubectl get --raw .../services/<svc>:<port>/proxy/...`). An MCP
   server would wrap a `curl` that needs no wrapping.
2. **No authentication story.** The plane's API endpoints are
   unauthenticated inside the cluster, and the only credentials in play
   (the snapshot auth key, the blackbox token) are secrets the MCP
   server would have to carry - exactly the surface ADR-029 and ADR-076
   keep out of reach.
3. **No healthy plane to talk to.** VMSingle was OOM-killed and stayed in
   `CrashLoopBackOff`; the TSDB answered nothing. An MCP server over a
   dead datasource is a server that returns confident nonsense.

**Revisit trigger.** All three of:

- the plane is green by its own acceptance criteria - the collector
  writes, the TSDB answers, the rules evaluate, the alerts reach the
  sink, and the inventory shows zero required job at `0/0`
  ([ADR-062](../adr/062-observability-logs-visualization-engines.md)
  gate);
- the API endpoints that would be wrapped are authenticated (or the
  decision to expose them unauthenticated is recorded on purpose);
- the diagnostics that need it are not answerable with the
  `victoriametrics-ops` skill plus `kubectl get --raw`.

Until then, the metrics path stays: `kubectl get --raw` for the APIs, the
`victoriametrics-ops` skill for the diagnosis, and
`scripts/check-vm-heartbeat.sh` for the witness.
