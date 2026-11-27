# 2026-11-23 platform and GitOps fixes catalogue

Status: Accepted evidence. Date: 2026-11-23.
Purpose: one durable map from observed issue to fix, PR, live proof and untouched scope for the literature/ROMM/platform chain closed on 2026-11-23.

## Delivery chain

| PR | Base → head | Merge commit | What landed |
| --- | --- | --- | --- |
| [#820](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/820) | `main` ← `pilot/chaptarr-evidence` | `0843ac41` | Literature closeout: rsoul/Stacks/Readarr verdicts, proxy SSOT, AA/VPN research, ADR-130 acceptance, Chaptarr skill/runbook. |
| [#821](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/821) | `main` ← `docs/gost-egress-plan` | `902573ad` | gost scope decision: media-only forward proxy, cluster-wide rejected, Tor/egress research. |
| [#822](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/822) | `main` ← `feat/gost-v3` | `21332f76` | gost v3 image pin, 45-assertion offline contract, disposable runtime proof. |
| [#827](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/827) | `main` ← `docs/chaptarr-live-attestation` | `cdb849d22` | Chaptarr W3 live evidence, W7/W8/W9 `NOT RUN`, key-safe `/dev/tcp` fallback, runbook ownership fix. |
| [#829](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/829) | `main` ← `fix/vaultwarden-ext-authz-restore` | `04f87d9a2` | Removed temporary break-glass; restored signed `ExternalAuth` filter byte-for-byte. |
| [#831](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/831) | `main` ← `feat/jellyfin-sso` | `9371c613` | Jellyfin SSO seed comment no longer terminates the single-quoted Python program. |
| [#834](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/834) | `main` ← `fix/longhorn-instance-manager-s3` | `9ca329f3` | Cilium ingress rule for `longhorn-system` → RustFS:9000, identity-visible namespace selector. |
| [#839](https://forgejo.athanor.local/forgejo_admin/athanor/pulls/839) | `main` ← `refine/romm-retirement` | `32bdcca3` | ROMM restore-drill PASS evidence and durable drill script fixes. |

## Issue → fix → proof

| Issue | Fix | Proof | Status |
| ----- | --- | --- | --- |
| rsoul/Stacks/Readarr backend confusion | Documented verdicts: rsoul needs Readarr's wanted list; Stacks is a denied-source download queue; Readarr archived with unusable metadata chain. | See XREF-002 in docs/research/external-research-index.md, PR #820. | Closed, no integration. |
| gost v2/v3 succession and scope | Corrected v2 maintenance / v3 active; media-only proxy scope; YAML optional for current `-L` listeners. | `docs/research/proxy-engine-map.md`, `gost-egress-scope-decision.md`, `gost-v3-migration.md`, PRs #821/#822. | Closed; live v3 rollout observed reconciled. |
| Chaptarr W3 persistence unknown | Gated pod delete; digest before/after identical; `db_ok=0`. | PR #827, tracker `odd/tasks/literature-realm.md` L40-L43. | PASS. |
| Chaptarr W7/W8/W9 | Blocked on real corpus; empty books/authors API recorded. | PR #827 L42-L43. | `NOT RUN`, operator-owned corpus/verdict. |
| Vaultwarden CI `identity-plane coverage` NEW failure | Restored the exact pre-diagnostic `ExternalAuth` filter; did not baselinen the finding. | PR #829; coverage `NEW 0 | STALE 0`; independent verifier GO. | Closed. |
| Jellyfin init `IndentationError` | Replaced `Flux's` inside single-quoted Python with `the Flux artifact filter`. | PR #831; `validate-kustomize` PASS 269/0/4. | Closed. |
| Longhorn S3 upload `i/o timeout` | Cilium ingress rule for namespace `longhorn-system` on port 9000; egress still constrained by `cnp-longhorn-external`. | PR #834; Hubble `EGRESS ALLOWED`, `INGRESS ALLOWED`, `FORWARDED`; curl 403 challenge. | Closed. |
| Longhorn restore PVC `WaitForFirstConsumer` deadlock | Reader pods created before waiting for PVC Bound. | PR #839; retry3 PVCs Bound and readers Ready. | Closed. |
| Longhorn `insufficient storage` for 5 GiB restore | Deleted eight orphan `Released` PVs and their Longhorn volumes after explicit authorization; reduced `storageScheduled` ~63 GB. | Live Longhorn node status and retry3 restore. | Closed; no Bound PVC touched. |
| Ownership assertion too strict | Robust rule: gid 568 and uid in `{0,568}`; uid 0 logged as advisory. | PR #839; retry3 metadata PASS. | Closed. |
| Personal-site `ImagePullBackOff` | Diagnosed missing/invalid Forgejo registry credential; mint request made. | Forgejo refused mint with 403 (`write:admin` missing); no value written. | Blocked on human-issued token. |
| x402 testnet `ImagePullBackOff` | Endpoint corrected from raw ClusterIP HTTP to `registry.athanor.local`; pull secret and signer/RPC still missing. | Worktree edit only; no durable rollout. | Blocked on human secret/funding decisions. |

## Protected objects and preserved state

- Romm source PVCs stayed `Bound`: `romm-data` → `pvc-cbd295ff-0976-4afb-9c0a-fdcfb937b9ca`, `romm-db-data` → `pvc-97b7c072-6718-470a-99c3-5c6b2418f7f8`.
- The `20261122` `longhorn-bak` snapshots were never deleted or modified. They remain `readyToUse=false` historical evidence, not usable backups.
- The retry3 retained `longhorn-bak` snapshots are the usable backup objects; all six retry3 `-drill-` objects were cleaned up after verification.
- Vaultwarden config, PVCs and ADR-134 were not changed; only the route filter was restored.
- No secret values were printed, persisted or committed. The fallback mint wrote nothing after Forgejo's 403.

## Explicit non-changes

- No Phase B acquisition/indexer work for Chaptarr; reader/OPDS decision remains deferred.
- No AA/VPN provider, payment, credential or deployment action; ADR-132 stays Proposed.
- No cluster-wide proxy; gost remains media-only.
- No x402 signer key seeding; fund-affecting decisions remain human-owned.
- No worktree/branch retirement; the operator has not given `limpia`.

## Evidence homes

- Postmortem: `docs/research/postmortem-2026-11-23-romm-restore-drill.md`.
- ROMM raw evidence: `odd/media-romm-retirement/handoff/restore-drill-evidence.md`.
- Chaptarr: `odd/tasks/literature-realm.md`, `docs/guides/chaptarr-live-attestation-runbook.md`.
- Cilium/S3: PR #834 body and Hubble evidence in the postmortem.
- Credential boundary: `docs/conventions/host-credential-standard.md`, `docs/adr/111-host-credential-provisioning-under-one-unlock.md`.
