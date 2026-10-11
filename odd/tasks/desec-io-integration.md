# ODD Integration: deSEC DNS + Let's Encrypt DNS01 (feat/desec-io)

**Route:** user-executed in a FRESH worktree cut from current `main` HEAD (human creates worktrees; agent never runs `wt`/`git worktree`). Independent of `feat/headscale` except for a two-line interface noted below.
**Authorized by:** user 2026-10-10 (read-only explore of all deSEC config complete; user runs the token ceremony).
**Launch gate:** Step 0 reconciled (token in Vault verified by ESO sync, not by reading values). Proceed work-unit by work-unit.
**TDD:** disabled (manifests). Verification = commands below + live checks where marked (needs kubeconfig, never blind).
**Delivery strategy:** 3 work-unit commits. Conventional commits only, no attribution, no push (publishing stays human-owned).
**Delegation mandate (user executes, scouts optional):** if subagents are used, coordinator writes ZERO edits before parallel scouts return file:line evidence; scouts return evidence only. If executed directly, work U1→U3 inline and record the fallback here.
**Scope constraint:** ESO consolidation + webhook HelmRelease authoring/wiring + uncomment sequence (ESO → issuer → test Certificate) + docs. Explicitly OUT: zone selection/ownership (user decision — `dedyn.io` new registrations are suspended upstream and were never used here; public names follow `<service>.athanor.<owned-zone>`), public routes for headscale (relay phase), removing the OpenBao internal PKI (it stays), secret values (names/paths only, never print). AGENTS.md + opencode.json untouched.
**Reference (verified 2026-10-10):** ClusterIssuer `desec-cluster-issuer-letsencrypt` (LE prod, solver `dedyn.io` → update to owned zone) expects Secret `desec-api-token` key `api-token`; base ESO `desec-api-credentials` matches it exactly (commented out at `base/security/kustomization.yaml:8`); production dup ESO expects property `token` → consolidate on the base one; `production/desec-webhook/` is orphaned (repository-oci digest-pinned, CNP, secret-store, 1-byte `desec-secret.yaml` placeholder, NO HelmRelease authored, NO kustomization, unreferenced); live: cert-manager 55d healthy, zero desec ESOs/issuers/webhook, `letsencrypt-desec-account-key` already exists (ACME registration done long ago — only the DNS-solving side is missing).

## Step 0 — reconcile inputs (do NOT skip)

1. Fresh worktree from main HEAD; record base hash. Tree clean. No other track owns `infrastructure/controllers/core/security/cert-manager/`.
2. Token ceremony done by user BEFORE U1: deSEC panel → token with DNS write on the owned zone → Vault `secret/data/k8s/cert-manager/desec` with BOTH properties `api-token` and `token` set to the same value (two ESOs expect different property names until U1 consolidates; values never printed, never committed).
3. Verify live baseline (names/status only): `kubectl get externalsecret -n cert-manager` (expect none desec), `kubectl get clusterissuers` (expect only openbao ×3), `kubectl -n cert-manager get pods` (cert-manager/cainjector/webhook Running; NO desec webhook yet).
4. If the Vault path, secret names, or live state differ from the reference above, STOP and report — do not invent the wiring.

## U1 — ESO consolidation + webhook chart wiring

1. Keep base ESO `desec-api-credentials` (matches issuer secret names); either delete the production dup or align it — record the choice with reason. Uncomment the base ESO line. Verify: `kustomize build` of cert-manager base/production + ESO `desec-api-credentials` syncs True live (Secret `desec-api-token` EXISTS — check names only).
2. Author the missing webhook HelmRelease (chart OCI `ghcr.io/pr0ton11/helm/cert-manager-desec-webhook`, keep digest pinning; follow the repo `chartRef` mold like cilium — old-style `sourceRef` cannot reference OCI per pinned schema `helmrelease_v2.json`). Wire it into the build (new `desec-webhook/` kustomization or into production — smallest coherent shape; reuse the existing `cnp.yaml` + `secret-store.yaml` from the orphaned dir if still accurate, delete what is stale including the 1-byte placeholder).
3. Verify: webhook pod Running, `APIService` for `acme.desec.io` available, `kubeconform` 0 invalid, `check-adr.sh` PASS.
4. Commit: `feat(desec-io): wire webhook chart and ESO binding`.

## U1 unlock decisions (2026-10-11, human-authorized)

- Digest: chart `0.1.5`, `sha256:3f855d90f38dcf29c5c3e2694177ae85e33f2f8f3c043f234570458750868a71` (helm + crane agree; stale `8cebd055…` returned MANIFEST_UNKNOWN, replaced — never truncated).
- HelmRelease values: `groupName: acme.desec.io` (chart default `acme.pr0ton11.github.com` mismatches issuer) + `secretName: [desec-token]` (human-authorized as-is; base ESO creates `desec-api-token` — mismatch recorded, surfaces in U2 DNS01 proof).
- Dup: deleted `production/desec-webhook/external-secret.yaml` (`desec-credentials`/`token` + `SecretStore`); SSOT is base `desec-api-credentials` (`ClusterSecretStore`, matches issuer). Stale `cnp.yaml` (placeholders), `secret-store.yaml` (0B), `desec-secret.yaml` (1B) deleted.
- Delegation fallback: `gentle-ai-explore` x3 failed → inline read-only exploration, zero coordinator edits before evidence; multi-file writer executed direct.
- U2 declared blocked-en-humano (no owned zone yet) — track stops after U1 commit.
- secretName verification (2026-10-11): chart 0.1.5 `values.yaml:3-6` says secretName is "the secret in which the deSEC API token is stored"; `templates/rbac.yaml:92-93` grants the webhook SA get/watch only on `resourceNames=.Values.secretName` ("It contains the token used to connect to deSEC"); live Role showed `resourceNames: [desec-token]` while the ESO creates `desec-api-token` and the issuer solver references it — mismatch real. Fixed to `[desec-api-token]` in follow-up commit.

## U2 — issuer + DNS01 proof

1. Uncomment the desec ClusterIssuer (update `dnsZones` from `dedyn.io` to the owned zone if known, else keep and record as pending). Uncomment NOTHING else yet (public Certificate stays off).
2. Apply a THROWAWAY test Certificate for a dummy record in the owned zone; watch Order → Challenge DNS01 → Ready True. Check `kubectl get challenges` green, then DELETE the test Certificate (ephemeral proof, not committed... if committed, mark clearly as test and remove in U3).
3. Verify: issuer Ready True; no interference with the 3 openbao issuers (their Certificates still Ready).
4. Commit: `feat(desec-io): enable issuer with DNS01 proof`.

## U3 — docs + handover interface

1. Update `production/desec-webhook/README.md` if strategy drifted during U1/U2; record the final Vault path + secret/property names in the track (names only).
2. Document the two-line interface for consumers (e.g. headscale `feat/headscale`): issuer name `desec-cluster-issuer-letsencrypt` + zone swap (`server_url`, `dnsZones`). No consumer changes in THIS track.
3. Full gates re-run: `kustomize build` (cert-manager overlays), `kubeconform`, `check-adr.sh`, label verifiers.
4. Commit: `docs(desec-io): close integration with handover notes`.

## Acceptance criteria

- ESO syncs True from Vault path (no values ever in git/chat); webhook pod Running; APIService available.
- Issuer Ready True; throwaway DNS01 Challenge went green and was removed.
- `kustomize build` of touched overlays succeeds; kubeconform 0 invalid; `check-adr.sh` PASS.
- 3 work-unit commits with the messages above, no attribution, unpushed.
- Follow-ups (NOT this task): real public Certificates per service, headscale `server_url` zone swap + external route (relay phase), ESO consolidation remainder if deferred, OpenBao PKI retirement decision (ADR-level, separate).
