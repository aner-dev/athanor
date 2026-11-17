# ADR-128: Personal Document Management on Folder + Toolkit-CLI, DMS Deferred

## Status

Proposed

- **Date:** 2026-11-17
- **Deciders:** Aner
- **Technical Domain:** Conventions

## Context

Personal bureaucracy (Factura E, receipts, medical paperwork, import invoices) grows from ~12 docs/year (unemployed, 1 Factura E/month) to a modeled ~80–150 docs/year once employed (pay stubs, private medicine, lab work, international purchases at ~3 docs each). A 10-year LIFESPAN corpus is 800–3,000 documents — trivially searchable with plain tools.

Two pilot-grade candidates were evaluated in `pilot/document-dms` (report in `odd/tasks/document-dms.md`): nexpaper was deployed and measured (idle ~109–170 MiB, OCR peak ~373–384 MiB RAM, 3–5 page OCR in 11–14 s, CPU bursts to ~1.3 cores against a 500m gate), and papra was verified as G0-strongest on paper (single container, embedded SQLite, 261 MB measured idle, 5,748 stars, active releases). papiro was rejected at G0 (0 stars, 3 days old at evaluation).

The decision needed: what is the default document store for the next years, and under what condition does a DMS enter.

## Decision

Adopt **folder + toolkit-CLI as the default document store**:

1. Documents live as files under `<vault>/facturas/YYYY-MM/` with canonical names (`YYYY-MM-DD-<tipo>-<origen>-<n>.pdf`), plus a flat `index.csv` (fecha,tipo,origen,archivo,sha256,notas) maintained with `mlr`.
2. The only tooling is the pinned CLI set: `pdftotext`/`pdfinfo` (poppler, host), `qpdf`, `pandoc`, `typst`, `mlr` (mise, exact pins), `tesseract` (host OCR). No always-on service.
3. Backup is a whole-folder copy to `s3://athanor-backups/documents/` (ADR-047 taxonomy), one artifact, no database to keep consistent.
4. A DMS (papra first, nexpaper reserve) enters **only** via a gated pilot (G0 identity → G4 agent API) and only when one of these holds: phone intake becomes habitual, content search becomes weekly, or the vault is shared. The `pilot/document-dms` nexpaper run stays report-only; it promotes nothing.

## Considered Options

- **paperless-ngx now:** rejected. Not for RAM (2–4 GB fits the 26 Gi headroom) but for ratio: 3–5 pods plus Postgres/Redis plus Django migrations to serve ~12 documents a year.
- **nexpaper now:** measured and working, but its upkeep (updates, two-piece backup, restore drills ≈ 4–8 h/year) exceeds its time savings (~2–3 h/year) at 80–150 docs/year. Stays a gated reserve.
- **papra now:** strongest LIFESPAN profile on paper, but unmeasured in this homelab. Stays the phase-2 pilot candidate, not the default.

## Consequences

### Positive

- **Durable state:** files plus a CSV index are readable with 2036-era tools regardless of which app survives; the format is the backup.
- **Zero idle cost:** no pods, no migrations, no backup-consistency drills; upkeep is `mise install --locked`.
- **Agent-native:** the consumer is a skill, and a CLI with mise shims is a more direct interface than a REST token plus a web UI nobody opens.
- **Reversible:** folder → DMS is an afternoon import; DMS → folder is a lossy export. This order keeps the second option open.

### Negative / Trade-offs

- **No phone intake, no full-text UI:** capturing from mobile and searching by content stay manual until a DMS is adopted. Accepted: neither is a current habit.
- **Discipline-dependent:** naming and indexing rely on the convention being followed; a DMS would enforce it. Mitigated by `scripts/document-vault-init.sh` scaffolding the layout.
- **Break-even documented:** at ~300–500 docs/year (or weekly content search) this decision should be revisited via a new ADR, not by drifting into a deployment.

## Related ADRs

- **ADR-047** (Bucket Taxonomy Expansion): backup target `s3://athanor-backups/<app>/`.
- **ADR-005** (Version Pinning with Mise): exact pins for the CLI set.
- **ADR-007** (Pathing Convention in IaC): naming discipline precedent.

## References

- `odd/tasks/economia-harness.md` (research + ROI model) and `odd/tasks/document-dms.md` (G0 verdict, gates G1–G4 with measured numbers) — feature-branch records, merged with their PRs.
- `docs/research/document-management-alternatives.md` — full comparison table and LIFESPAN rationale.
- SelfHost Atlas papra guide (checked 2026-11-16): single container, embedded SQLite, 261 MB measured idle.
