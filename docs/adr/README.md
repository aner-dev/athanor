# Architecture Decision Records — `athanor` homelab

Decisions governing the `athanor` single-node homelab cluster live here. Read this first to know which decisions are load-bearing and which are history. Decisions are never deleted; they are superseded or deprecated per ADR-053.

## Quick path

1. **To understand a decision:** open the ADR, check the `Status` line under the title (under 5 seconds).
2. **To propose a change:** copy the required sections from ADR-053 §6 (`053-adr-lifecycle-standard.md`), name it `NNN-your-slug.md` where `NNN` is `(highest existing number + 1)` — check with `ls docs/adr/[0-9]*.md | sort -V | tail -1` (054 at time of writing).
3. **To replace a decision:** write a new ADR + add bidirectional links (see below). Never rewrite an accepted decision in place.

## Governance

| Rule | Source |
|------|--------|
| Lifecycle, valid statuses, supersession semantics, immutability | [ADR-053](053-adr-lifecycle-standard.md) |
| Mechanical audit rules, empty files, duplicated numbers, title drift | [ADR-054](054-adr-audit-and-enforcement-standard.md) |

Only four statuses are valid per ADR-053. No `Rejected`, `Draft`, or `On Hold`:

| Status | Meaning |
|--------|---------|
| `Proposed` | Under discussion, not yet binding |
| `Accepted` | Active and authoritative |
| `Deprecated` | No longer applies, no replacement exists |
| `Superseded by ADR-NNN` | Replaced by a newer ADR |

## Creating a new ADR

1. Read ADR-053 §5–§7 for numbering, required sections, and status format.
2. Create `NNN-title-slug.md` where `NNN` is `(highest existing number + 1)`. Numbers are never reused. Filename `NNN` is canonical — if the title says a different number (legacy drift), filename wins.
3. Use this header (Status is required per ADR-053; Date/Deciders/Domain are recommended conventions from newer ADRs):

```markdown
# ADR-NNN: Descriptive Title

- **Status:** Proposed
- **Date:** YYYY-MM-DD
- **Deciders:** Aner
- **Technical Domain:** Networking | Storage | Security | GitOps | Observability | S3 | Documentation Governance
```

4. Include the five required sections: Title, Status, Context, Decision, Consequences. Optional: Decision Drivers, Considered Options, Related ADRs, References.
5. If superseding: new ADR adds `- **Supersedes:** ADR-XXX (Title)` and old ADR status becomes `**Superseded by:** ADR-NNN (Title)`. Both links are mandatory — a one-directional link is a defect per ADR-053 §2 and ADR-054.

## Supersession chains

Active chains and known broken links are tracked in `INDEX.md` (thematic index, planned — see Next step). Today the only confirmed broken pair is `047 → 034` (missing back-reference), recorded as tech debt in ADR-054.

## Known tech debt (from ADR-054 audit)

Honest snapshot so readers don't trust stale records blindly. Source of truth is ADR-054 — do not update this summary here:

- Duplicated number `013` (`013-ip-pools.md` + `013-network-segmentation-strategy.md`)
- Empty files: `002`, `013-ip-pools`
- 5 files missing a status line: `002`, `004`, `010`, `013-ip-pools`, `016`
- Title-number drift / missing `ADR-NNN` prefix in ~27 files (legacy `# ADR [0-9]` separator style)

New ADRs must not reproduce these patterns.

## Homelab context

ADRs here govern load-bearing choices across:

- `apps/` — workloads (HelmRelease + Kustomize per service)
- `infrastructure/` — shared platform (CRDs, controllers, Cilium policies, certs)
- `clusters/athanor/` — Flux entrypoints and bootstrap layers
- `tofu/` — provisioning only (never the same resource GitOps reconciles)
- Cross-cutting standards: Kustomization label SSOT (ADR-045), Cilium namespace-prefixed matchLabels (ADR-040), 4-bucket S3 taxonomy (ADR-047), IaC pathing (ADR-007)

Related docs: `docs/conventions/`, `docs/guides/`, `docs/til/`.

## Next step

- `INDEX.md` — thematic map (GitOps, Networking, Storage, Security, Observability, S3 → governing ADRs) + full supersession list. Planned as the immediate follow-up to this README.
- `template.md` — Michael Nygard template extraction. Until it exists, ADR-053 §6 is the template source of truth.
