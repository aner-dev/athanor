# Secret Management — Assembly (Single Entry Point)

**Status:** Accepted assembly (S1). Links, doesn't rewrite: doctrine lives where
it already lives; this page routes.
**Covers ODD S1.** T2 pieces have landed (S2a–e, same branch); links below are live.

## Which standard a new workload follows

Default: **ESO + OpenBao via the payload contract.** SOPS only for the
alerting path.

1. Declare shape in `contracts/contract.yaml` per the
   [payload contract standard](../conventions/external-secrets-contract.md)
   ([ADR-088](../adr/088-secret-payload-contract.md)).
2. Converge: `mise run bao:converge` creates the OpenBao entry from that shape.
   Tofu never writes payloads (ADR-088 §7).
3. Project with an `ExternalSecret` manifest derived from the contract (K3
   projection).
4. Verify by effect: `mise run bao:audit --live`, then confirm the consumer
   sees the value (digest comparison, never plaintext).
5. SOPS exception only: alerting-path observability per
   [ADR-029](../adr/029-sops-over-eso-openbao-for-alerting-path-observability.md)
   and Flux decryption per
   [ADR-032](../adr/032-flux-sops-secret-management-and-decryption-strategy.md).

Full rationale and mechanics: [homelab-secret-management.md](homelab-secret-management.md)
— §§1–4 (synthesis, RBAC/ESO logic, implementation, K8s-auth login flow),
§§6–9 (never dereference a live Secret, rotation, payload contract,
adopt-alias per [ADR-095](../adr/095-openbao-adopt-alias-without-rotation.md)).

Operator HOW: [bao-operator skill](../../.agents/skills/bao-operator/SKILL.md)
(auth without leaking a token, digest-not-plaintext diagnosis, mount-flag form).

## Unskippable constraints

### Agents

- **MATERIAL intocable:** forma sí, valores nunca — never print, commit, or
  resolve a secret value; never read `.sops.yaml`, `*secret*`, `*credential*`,
  `*key*` files, nor live `Secret` `.data`. Compare `sha256` digests, never
  plaintexts ([TIL: kubectl Secret dereference](../til/2026-10-18-kubectl-secret-data-dereference.md)).
- **Root token:** only for the explicitly authorised operation, inline
  substitution in one command, never on disk (`~/.vault-token` must not exist).
  See the bao-operator skill.
- **Privileged ceremonies:** the agent executes, the human gates — no
  human-relay loops. Pre-brief, one shell, shape-only outputs, file handoffs,
  verify-before-shred.
  Home: `docs/conventions/agent-privileged-ceremonies.md`.
- **`mise` backends only** — no bare `npx`/`npm`.
- ESO path gotcha: the mount is `secret/` — `k8s/...` 403s, use
  `-mount=secret k8s/<ns>/<app>`; a `403` is a wrong path, not a permissions
  problem. ESO normalizes the path but not the key
  ([TIL](../til/2026-10-19-eso-normalizes-the-path-but-not-the-key.md));
  ESO `password` generator is not rotation
  ([TIL](../til/2026-10-19-eso-password-generator-is-not-rotation.md)).
- SOPS age-key mismatch → `updatekeys`
  ([TIL](../til/2026-07-31-sops-age-key-mismatch-updatekeys.md)).

### GitHub

- Forgejo is canonical; GitHub is mirror + portfolio. Credentials for API work
  only — never for pushing feature branches.
- Rules (which credential/scope/profile):
  [github-cli-standard](../conventions/github-cli-standard.md). Ceremonies
  (mint/rotate/revoke per class C1/C1a/C2/C3):
  [github-credentials-runbook](github-credentials-runbook.md).

### Public exposure

- Topology and secret shape are publishable only per the redaction boundary;
  values never leave OpenBao. Contract declares shape, never material
  ([contract standard §1](../conventions/external-secrets-contract.md)).
- Enforcement: `mise run bao:audit` /
  `bash scripts/validate-secrets-contract.sh` (contract ↔ live mount ↔
  manifests).

## T2 pieces (landed in-branch — links live)

- [SOPS implementation manual](sops-implementation-manual.md) (S2a)
- [New-workload worked example](secret-worked-example.md) (S2b)
- [Publish/redaction rules](../conventions/publish-redaction-rules.md) (S2c)
- [Rotation decision tree](secret-rotation-decision-tree.md) (S2d)
- [Human-vs-agentic responsibility matrix](human-vs-agentic-responsibility-matrix.md) (S2e)
