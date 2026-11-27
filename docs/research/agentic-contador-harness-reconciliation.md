# Agentic contador harness reconciliation (2026-11-24)

Status: reconciled evidence; supersession executed by ADR-143/144 on 2026-11-24, no new legal conclusion.
Scope: sysadmin, PKM, homelab worktrees and Engram.

## Verdict

The operator did build an agentic accountant harness. The goal is self-service fiscal preparation under human command, **not** a default paid contador. Engram 2232 is the clearest statement of that preference: factual data intake and rule checks belong to the agent; legal classification, licensed acts and signature stay human-owned. ADR-143 records the assisted-PC emission mechanics and credential custody; ADR-144 now encodes the gate: routine drafts are self-service `CANDIDATE_ONLY`, the human issues the Factura E and captures the CAE, the agent never emits/signs/submits, and the contador is event-triggered escalation. ADR-135 is no longer the next step.

## Evidence by surface

- **Engram 2232** — preference: own an agentic accounting harness for monotributo/Factura E; paid contador only as event-triggered escalation. It names the private finance SSOT (`AGENTS.md`), the licensed-duties note, ADR-134 and the need for a new superseding ADR to change the old “contador OK” gate.
- **Engram 2204/2210** — ADR-128 document-management path, PR #597, and the paperless-ngx rejection in favor of folder + pinned CLI. The stale `artx3` worktree copy of the tracker shows T5 blockers, but PR #597 merged the economia-harness slice; PR #793 for the ADR-128 status/guide remained open in that session. Do not treat the stale copy as current state.
- **Engram 2267** — session summary records T9-T13: intake schema, vendored ARCA rules, `CANDIDATE_ONLY` calculation engine, private ledger, report-only due check and `contaduria-router` skill. It recorded ADR-135 as the next step to supersede ADR-134's “contador OK” gate; that step is executed by ADR-143/ADR-144 (2026-11-24), not pending.
- **Homelab worktrees** — the `artx3` worktree contains the original economia-harness ODD and economia-contador skill. The skill is educational: it prepares and cites; it never issues comprobantes, requests CAE or signs.
- **PKM** — contains related boundary notes, but its pointer to the licensed-duties note is dangling inside PKM; the actual SSOT is the private finance path named in Engram.
- **Sysadmin** — no tracked contador/factura/OWS/x402 evidence was found in the observed surface. Generic harness doctrine exists, but it is not the contador harness.

## What remains

1. DONE (2026-11-24): the supersession recorded in Engram 2267 landed as ADR-143 (assisted-PC emission mechanics and credential custody) and ADR-144 (self-service `CANDIDATE_ONLY` gate, human emission/CAE, contador escalation). ADR-135 is retired as the planned next step.
2. Factual company data for T1 before any real fiscal run.
3. Human decision employment vs services.
4. Private vault/ledger state with real values; never in git.
5. Primary-source freshness and hashes for ARCA rules.
6. Human signature/filing for licensed acts.

No agent should infer a legal verdict, issue a Factura E, request CAE, or file anything from this reconciliation.
