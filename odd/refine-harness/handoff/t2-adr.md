# Handoff T2 — ADR-115 supersedes ADR-080

Date: 2026-11-11. Route: inline (parent), lane `L2-L3 local`.

## What landed

- New `docs/adr/115-agent-exec-lanes.md`, Status `Accepted`, `- **Supersedes:** ADR-080`.
  Decision: read-only verbs are the default and need no per-case authorization; the
  read-only class is **named per lane in a skill** (a command is read-only because a skill
  lists it, not because an agent judged it harmless); lanes price the verb using the
  vocabulary `check-odd-plan.sh` enforces; mutation needs a per-operation ceremony naming
  the exact command and object, recorded verbatim in the plan log, with no standing
  authority and no speculative minting; no credential is granted; 080 §1 (no admin
  kubeconfig in a sandbox) is carried forward; the host plane stays ADR-112.
- `docs/adr/080-agent-observer-read-only-access.md`: single status declaration replaced
  with `- **Status:** Superseded by ADR-115 (...)` (ADR-053 §2 bidirectional requirement;
  one declaration line, so check [2] still sees exactly one).
- `docs/adr/INDEX.md`: 080 row status → `Superseded by ADR-115` + note rewrite; new 115
  row in Security & Secrets; new row in `## Supersession chains`.

## Evidence

`bash scripts/check-adr.sh` → `ADR check: 113 files, 112 INDEX rows`, checks [1]–[6] OK,
`PASS`.

## Why a supersession and not an amendment

080 was `Proposed`, so it never bound anything, and the practice it forbade is already
canonical in `headscale-operator:26` and `bao-operator:62`. A rule the repo breaks daily
teaches readers to ignore the ADR set; the honest record supersedes it and carries forward
the parts that still hold.
