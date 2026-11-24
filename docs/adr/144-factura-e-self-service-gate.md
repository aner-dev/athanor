# ADR-144: Factura E Self-Service Gate — Candidate-Only Agent, Human Emission, Accountant Escalation

## Status

Accepted

- **Date:** 2026-11-24
- **Deciders:** Aner
- **Technical Domain:** Conventions (personal document workflow), Agent Harness, Security (host credentials)
- **Supersedes:** ADR-143 (Factura E Emission Channel — Assisted PC First, Gated WSFEX)

## Context

ADR-143 established an assisted PC channel for Factura E: the agent prepared and validated a draft, the human issued the comprobante in ARCA Comprobantes en línea, and the agent archived PDF + CAE. It also left a default production gate requiring a contador OK before any real WSFEX call.

The operator later clarified the actual goal: own an agentic accounting harness for recurring monotributo/Factura E bureaucracy, with a paid contador as event-triggered escalation rather than a default gate. Engram 2232 records this preference; Engram 2267 records the harness work already done (intake schema, vendored ARCA rules, `CANDIDATE_ONLY` calculation engine, private ledger, report-only due check and `contaduria-router` skill). The licensed-accountant boundary lives in the private finance SSOT, not in git.

ADR-143 remains valid for the emission mechanics and credential custody. Only the default decision gate changes: the agent may prepare and validate drafts self-service, but it must never perform the fiscal act.

## Decision

Adopt a self-service + escalation gate for Factura E:

1. The agent may load the intake schema, apply vendored ARCA rules, run `CANDIDATE_ONLY` calculation, check due dates, prepare a Factura E draft and guide the human through the ARCA PC flow.
2. The agent never calls `FEXAuthorize` in homologation or production, never signs a fiscal document, never handles the fiscal key, and never submits or files anything. `WSAA` signing and SOAP emission remain disabled in every agent path.
3. The human issues the Factura E in ARCA Comprobantes en línea, records the CAE, and explicitly states that the emission was completed. The agent then archives the PDF + CAE under the ADR-128 convention and records only done/pending state without PII or real amounts in git.
4. A paid contador is escalation, not the default gate. Escalate for licensed acts, legal classification (`régimen`, falso monotributista, RI/society planning), complex IIBB, defence/signature, and the event triggers recorded in the private finance SSOT. Routine draft preparation does not require a contador.
5. Production WSFEX remains disabled. Any future programmatic emission, including homologation calls by the agent, requires a new ADR that Supersedes this one, an independent verifier, and explicit per-operation human authorization.
6. Credential custody from ADR-143 is unchanged: no ARCA certificate, private key, WSAA Token/Sign, PII or real amount enters git, chat, Engram, CI or the worktree.

## Consequences

### Positive

- Removes the paid-contador default from routine, self-service fiscal preparation.
- Preserves the irreversible act as human-owned: the agent prepares; the human emits and captures CAE.
- Reuses the agentic accountant harness already built instead of re-litigating the licensed-accountant boundary.
- Keeps programmatic WSFEX disabled until a future, explicitly reviewed decision.

### Negative / Trade-offs

- The agent cannot automate production emission or reduce the human click path below Comprobantes en línea under this ADR.
- The operator must still decide when an escalation trigger fires; the agent names the ambiguity and asks, never issues a legal verdict.
- Private finance values remain outside git, so the agent works with schemas and status, not raw amounts.

### Risks — independent verifier required before any future production emission

- Irreversible fiscal act: this ADR forbids agent emission; any future gate must prove human token, verifier sign-off and rollback path.
- Credential boundary: fiscal keys and tokens must remain outside git/chat/CI; ADR-111 and ADR-143 custody rules stay in force.
- External ARCA contract: endpoints, field rules and WSAA behaviour can change; future programmatic work must re-check primary sources rather than inherit ADR-143 evidence as current.

## Related ADRs

- **ADR-143** (Factura E Emission Channel — Assisted PC First, Gated WSFEX) — historical emission mechanics and credential custody; this ADR changes only the default gate and agent boundary.
- **ADR-128** (Personal Document Management: Folder + Toolkit-CLI, DMS Deferred) — archive convention for PDF + CAE.
- **ADR-111** (Host Credential Provisioning Under One Authorized Unlock) — scoped-process credential pattern.

## References

- `odd/factura-e-emission-assist/handoff/t9-t13-panorama.md` — harness panorama.
- `docs/research/agentic-contador-harness-reconciliation.md` — Engram/harness reconciliation.
- Private finance SSOT (not in git): licensed acts and contador escalation triggers.
