# Factura E self-service ADR gate
Status: Active. Date: 2026-11-24 (last Status change).
Branch `docs/factura-adr-144` based on `forgejo/main`.
Lane: L2-L3 local (ADR governance only; no ARCA call, credential or live emission).
Risk: item 1 (irreversible fiscal emission; this ADR must keep emission human-owned)

## Specs

- **S1** "Sí: ADR-144" — first land the unmerged Factura E ADR under a free number, then supersede its default contador gate.
- **S2** "Self-service + escalado" — self-service CANDIDATE_ONLY preparation and draft validation are the default; paid contador escalates licensed acts and event triggers.
- **S3** "Nunca emitir/firmar" — the agent never calls production FEXAuthorize, never signs a fiscal document, and never files anything; the human issues the Factura E and captures CAE.

## Tasks

- T1 (S1) — Recover the accepted, unmerged Factura E ADR and land its historical decision as ADR-143 with an atomic INDEX row. Route: parent inline. Status: done. Commit: pending.
- T2 (S1-S3) — Author ADR-144 Superseding ADR-143: self-service + escalation gate, agent never emits/signs, production WSFEX remains disabled unless a future ADR supersedes this one. Route: parent inline. Status: done. Commit: pending.
- T3 (S1-S3) — Atomic INDEX rows, supersession chain and `check-adr` 7/7. Route: parent inline. Status: done. Commit: pending.
- T4 (S1-S3) — Independent verifier, PR, CI and merge. Route: parent inline. Status: in progress. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "4: dame las preguntas necesarias para supersedear esa ADR-135, explicame que implementa y te digo si la acepto o no."
- L2 (operator decisions, 2026-11-24): "Sí: ADR-144"; "Self-service + escalado"; "Nunca emitir/firmar".
- L3 (decisions + evidence, 2026-11-24): operator accepted "Sí: ADR-144", "Self-service + escalado" and "Nunca emitir/firmar". Recovered the unmerged accepted Factura E ADR as ADR-143 under the free number and authored ADR-144 superseding only the default gate and agent boundary. `scripts/check-adr.sh --base forgejo/main`: PASS 7/7 over 142 files / 140 INDEX rows; scope checks and diff-check PASS.
