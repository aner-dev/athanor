# ADR Audit Report — 2026-10-03 (v1)

Versioned debt ledger for the ADR-055 close-out session. Normative rules live in ADR-053 (lifecycle) and ADR-055 (governance); this file records what changed, what remains, and how to verify. It states no new rules.

Baseline: `docs/adr/INDEX.md` v1 snapshot (`2026-10-01`). End state: file statuses verified record-by-record against live `Status` lines on `2026-10-03`; `INDEX.md` v2 mirrors them.

## 1. Status flips this session (before → after)

### Docs governance

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 054 | No Status line | Superseded by ADR-055 | `b9148ed` docs(adr): draft ADR-055 governance standard (Supersedes ADR-054) |

Why: category error (mutable audit debt inside an immutable standard) plus bootstrap failure (no Status line of its own). History retained; only the status line added. New record 055 (`Proposed`) carries the normative content.

### GitOps / Flux — no Accepted flip; one Proposed fix

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 010 | Missing status (notes-only) | Proposed | `8b8802d` docs(adr): mechanical GitOps fixes (003,010,030-032,043) |

Title/link-only (no status change): 003 and 010 missing `ADR-NNN` prefix fixed; 043 title corrected (filename wins); truncated blocks in 031/032 closed with `Consequences` shells; broken slug reference in 030 fixed. Kept Accepted: 003, 014, 030, 031, 032, 038, 043. Kept Proposed: 001.

### Networking / Cilium / Gateway / DNS — two supersessions, one deletion

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 011 | Accepted | Superseded by ADR-056 | `4f21931` docs(adr): add ADR-056 gateway consolidation (Supersedes ADR-011) |
| 022 | Accepted | Superseded by ADR-057 | `a96a687` docs(adr): add ADR-057 Cilium identity consolidation (Supersedes ADR-022) |
| 013-ip-pools | Present, 0 bytes, duplicate NNN | Deleted (number retired, never reused) | `0150087` docs(adr): mechanical Networking fixes (013,025,042,044,049) + remove 0-byte 013-ip-pools duplicate |

Why 011: Traefik-era decision contradicted by Accepted ADR-026 (placement) + ADR-050 (exposure); ADR-056 routes to that pair. Why 022: raw `k8s:`-prefixed `matchLabels` peer matching contradicted by Accepted ADR-025 (`namespaceSelector` axis) + ADR-040 (prefixed-`matchLabels` axis); ADR-057 routes to that pair and reconciles the 025↔040 axis split. Title-only: 013-network (012→013), 042 (041→042), 044 (042→044), 049 slug typos fossilized. Kept Accepted: 013-network, 025, 026, 027, 037, 040, 041, 042, 044, 049, 050.

Committed as `a6d1b25` docs(adr): add 037/044 CoreDNS scope-delimiting Related links — mutual scope-delimiting `Related ADRs` on 037 (data-plane DNS baseline) ↔ 044 (control-plane decoupling axis); both stay Accepted.

### Storage / Longhorn + S3 / RustFS — three deprecations, one supersession

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 002 | Missing status (0 bytes) | Deprecated | `d8b9c0e` docs(adr): mechanical Storage+S3 fixes (002,004,006 deprecated; 012,023,034,047) |
| 004 | Missing status (notes-only) | Deprecated | `d8b9c0e` |
| 006 | Invalid (`Proposed / Accepted` dual) | Deprecated | `d8b9c0e` |
| 034 | Accepted (broken pair: 047 declared `Supersedes`, no back-ref) | Superseded by ADR-047 | `d8b9c0e` |

Why 002/004: never load-bearing (empty / notes-only); decision lives in ADR-012/023. Why 006: dual status plus evaporated Vault context, misfiled under Storage. Why 034: 4-bucket taxonomy in ADR-047 replaced the 2-bucket decision; back-reference line added, closing the broken pair. Title-only: 012 (001→012), 023 (004→023), 047 heading to `# ADR-047:`. Kept Accepted: 012, 023, 035, 047, 052.

### Security / Secrets / PKI — no status flips; mechanical only

| Scope | Change | Commit |
|-------|--------|--------|
| 017, 019, 021, 028, 029, 039, 046, 018 | Title-prefix/number fixes (filename wins), broken internal refs corrected | `8c4dcad` docs(adr): mechanical Security fixes (017-019,021,028,029,039,046,048) |
| 033 ↔ 039 | Mutual `Related ADRs` added (lifecycle/backup vs topology/storage axes) | `2859bb9` docs(adr): add ADR-059 OpenBao DR reconciliation (033/039 Related, no supersession) |

No record superseded: the 033-vs-039 DR divergence is a layer split (S3 cadence/gate vs single-replica volume recovery), indeterminate per ADR-053 §2. ADR-059 (`Proposed`) records the verdict; both stay Accepted.

### Observability — one status fix, Related-only refinement

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 016 | Missing status (no Status section) | Accepted | `a535bbe` docs(adr): mechanical Observability fixes (016,024,051) + Related triangle |

Related triangle 016↔051↔024 added; ADR-060 (`Proposed`) records the refinement verdict (051 specializes 016 per workload type; no reversal), so both stay Accepted — `bd427a8` docs(adr): add ADR-060 observability refinement (016/051 Related, no supersession). Title-only: 024 (`# ADR 024:` → `# ADR-024:`), 051 (`ADR-036` + `Monitorin` typo → `# ADR-051:`).

### Registry / OCI + Conventions / IaC — one supersession

| ADR | Before (v1) | After | Commit |
|-----|-------------|-------|--------|
| 020 | Accepted | Superseded by ADR-058 | `a90a664` docs(adr): add ADR-058 label SSOT consolidation (Supersedes ADR-020) |

Why 020: `includeSelectors: true` + blanket `part-of` example contradicted by Accepted ADR-045 (`false`, sole-transformer SSOT) + ADR-036 (prune blanket `part-of`); ADR-058 names both overrides. Title-only: 005 (`# ADR-005:`), 007 (frontmatter-vs-heading double title resolved), 015 (005→015 + `Related: ADR-005`), 020 (004→020). Kept Accepted: 009, 005, 007, 036, 045. Kept Proposed: 008, 015 — `bd4e033` docs(adr): mechanical Registry+Conventions fixes (005,007,009,015,020,036,045).

### INDEX v2 (committed as `6cd947b`)

`docs/adr/INDEX.md` rewritten: domain tables carry the live statuses above, full supersession-chain section (054→055, 011→056, 022→057, 020→058, 034→047; Related-only 033↔039↔059 and 016↔051↔060 marked non-superseding), Deprecated list (002/004/006), deleted-`013-ip-pools` note, and the atomic-update maintenance rule. Snapshot date `2026-10-03`.

## 2. Residual debt (for humans, in priority order)

1. **Six `Proposed` records await an acceptance decision.** 008, 010, 015, 018 (pre-existing proposals) and 055–060 (this session's governance + consolidation records) are not binding until a human accepts them. Accepting 055–058 flips the five `Superseded by` targets from pending to settled history; until then the chains rest on Proposed authority.
2. **ADR-048 truncated content.** `048-openbao-secrets-path-standardization.md` ends abruptly mid-Decision (the `hcl` fence is closed but the generator example is cut off); no `Consequences` section exists. Permitted fix per ADR-053 §3: add the missing section shell without touching Context/Decision.
3. **ADR-016 empty `Consequences` shell.** The `## Consequences` heading (line 38) is immediately followed by `## Related ADRs` with no content. Permitted fix: add the shell entries describing the distributed-model trade-offs, or record explicitly that consequences are deferred.
4. **One-way `051 → 042` link.** ADR-051 line 67 references ADR-042 (telemetry scraping background) but ADR-042 carries no back-link. Permitted fix: append a `Related ADRs` line on ADR-042 pointing at ADR-051.
5. **008-vs-009 dependency inversion (partially addressed).** Accepted ADR-009 assumes Proposed ADR-008 (Harbor registry); this session added a `Related ADRs` entry on 009 marking 008 as a pending Proposed assumption. Remaining human decision: accept 008 or leave the assumption marked pending.

## 3. Verification pointers

- **Status tally (live files, `2026-10-03`):** 41 Accepted · 11 Proposed (001, 008, 010, 015, 018, 055, 056, 057, 058, 059, 060) · 3 Deprecated (002, 004, 006) · 5 Superseded (011→056, 020→058, 022→057, 034→047, 054→055). Total 60 files; `013-ip-pools` deleted.
- **INDEX-vs-file consistency:** every INDEX v2 row status was checked against its file's `Status` line during the rewrite (method: per-file `grep` of `## Status` / `**Status:**` / `**Superseded by:**` blocks across `docs/adr/0*.md`). Result: match on all 60 rows.
- **Mechanical check (Phase 4, not yet built):** `scripts/check-adr.sh` does not exist yet — `scripts/` currently holds `fetch-crds-cilium.sh`, `fetch-crds.sh`, `sync_schemas.sh`, `resources/`. The INDEX maintenance rule references the `scripts/check-adr.sh` path regardless; Phase 4 will create it (status vocabulary, exactly-one-status, bidirectional links, filename-wins, NNN uniqueness, INDEX-vs-file consistency).
- **Manifest checks:** no workload manifests were touched this session, so no `kustomize build` / `kubeconform -strict` / `flux build` runs were required. If Cilium policies change later: `kubectl apply --dry-run=server -f <file>` (cluster must be reachable).
