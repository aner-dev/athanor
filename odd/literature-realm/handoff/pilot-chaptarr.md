# Handoff envelope — pilot/chaptarr (reconstructed 2026-11-22)

This envelope was not written by the original execution session. It is reconstructed from `odd/tasks/literature-realm.md` L7-L11 so the completed tasks cite an envelope path, per `scripts/check-odd-plan.sh` rule S6. It records evidence, not a second execution.

| Task | Result | Evidence in the feature doc |
|---|---|---|
| T1 | done | L7: 817 path refs extracted; misses were `scripts/test-*.sh` now under `tests/scripts/` |
| T3 | done | L9: 4349 vault targets, 2506 unresolved, zero ever deleted; no edit needed |
| T4 | done | `docs/research/text-formats.md` authored; L3/L4 format facts |
| T5 | done | ADR-130 authored with INDEX + domain-table update; L3 |
| T6 | done | `.agents/skills/arr-stack-agentic-skills/SKILL.md` authored as router |
| T7 | done | L11: app-template envelope, `/config` own PVC, `/data` without subPath, gost egress correction in L14; validation reported in L11 |
| T8 | done | See XREF-002 in docs/research/external-research-index.md for the curated evaluation + INDEX row; scoped `check-doc-links` PASS (1 file, 0 findings); L19 |
| T9 | done | Pending-ops table in the research doc and L18 in this tracker; external grant and live attestation remain open |
| T10 | done | F4-F7 paid in `odd/literature-realm/testing-plan.md` §1/§2.1 and L20: tagged PingController, README/release, issues #119/#376, upstream tests/CI; W1-W9 remain `not-run`, workload `unverifiable`, pair `INCOMPLETE` |
| T11 | partial | Lane-only overlay at `apps/media/chaptarr/k3d/`; after local chart render + image import + namespace fix the pod ran: W1/W2/W4/W5/W6 filled (568, RO root, 200, 401, two 568 dirs). CNP GATE green, contract INCOMPLETE; W3/W7/W8/W9 need live; L22-L26 |
| T12 | done | `docs/research/proxy-engine-map.md` SSOT + INDEX row + stale tinyproxy correction; scoped doc-links and odd-plan PASS; L28-L29 |
| T13 | done | L14 skill gap already closed upstream by commit `56354fa6f`; `design-cilium-policy` cites ADR-122 and orders proxy → CIDR → `toFQDNs`; no duplicate edit; L30-L31 |
| T2 | done | Scoped pkm grant; two dangling pointers repaired to `arr-stack-standards.md` + `arr-stack-topology.md`; pre-existing vault diff preserved; L32 |
| T14 | done | `docs/guides/chaptarr-live-attestation-runbook.md` with W3/W7/W8/W9 commands, ownership, PASS/STOP and evidence template; no live execution; L33-L34 |
| T15 | done | ADR-130 Accepted, INDEX row + chain note atomic, `check-adr.sh` 7/7; L35-L36 |
| T16 | done | Reader deferral logged; See XREF-001 in docs/research/external-research-index.md for the curated decision + INDEX row; docs-only, no payment/provider/deployment; L35-L36 |
| T17 | done | `.agents/skills/chaptarr` + API reference, AGENTS registration and API-backed runbook; human chooses/authorizes, agent executes and records; key never printed; L37-L38 |

## What this envelope does not prove

- W1-W9 of `odd/literature-realm/testing-plan.md` are still `not-run`; the workload verdict is `unverifiable`, not accepted.
- The metadata leg was corrected from `toFQDNs` to the gost proxy in L14, and the skill boundary gap was carried to T8.
- No acquisition surface was opened; S8 still holds.

## Continuation

See T8-T11 in `odd/tasks/literature-realm.md`: research doc, pending-ops catalogue, F4-F7 fetch debt (paid in T10/L20), then the k3d claim/StorageClass overlay and lane run.
