---
name: contaduria-router
description: >
  Trigger: monotributo, Factura E, CAE, borrador, Recategorización, IIBB, VEP,
  Clave fiscal, vencimientos ARCA, contador matriculado, company-data intake,
  cálculo de topes, ROI del contador. Router for the contaduría lane under
  ADR-143/144: self-service CANDIDATE_ONLY draft prep, human emission and CAE,
  contador escalation for licensed acts and event triggers. Names owner and
  boundary; decides no fiscal or legal question. Pointers only; no real values,
  no doctrine copies, no secrets.
license: Apache-2.0
metadata:
  author: athanor-homelab
  version: "1.1"
---

# Contaduría router (route only)

Scope: this repo plus the existing private finances lane. ADR-143 records the
assisted-PC emission mechanics and credential custody; ADR-144 is the current
gate. This skill does not teach fiscal rules, compute verdicts, emit documents,
or replace a licensed accountant. If a rule starts being written here, it
belongs to an owner named in the dispatch table; leave the pointer and move on.

## Activation Contract

Activate on a request that names a fiscal concept, a Factura E artifact, an
emission/archive step, a deadline, a licensed act, a contador ROI question, or
company-data intake. Also activate when another skill needs to know which
contaduría owner applies before doing work.

Three steps, in order:

1. Match the request to one or more dispatch rows. If no row matches, report
   "no route" and stop — do not invent a lane.
2. Load only the owner(s) named in those rows, not the whole finances corpus.
3. Respect the boundary column before acting; hand back state, never values.

Out of scope here: interpreting a norm, deciding a classification, submitting a
comprobante, signing anything, or deciding whether to hire a professional.

## Hard Rules

- **ADR-144 is the default gate.** Routine draft preparation is self-service
  `CANDIDATE_ONLY`; a contador is escalation, not a gate. Escalate only licensed
  acts, legal classification, complex IIBB, defence/signature and the event
  triggers in the private finance SSOT; name the ambiguity, never issue a
  legal verdict.
- **No fiscal act by the agent.** Never call `FEXAuthorize` in homologation or
  production, never sign, never submit or file anything, never touch the fiscal
  key or WSAA Token/Sign. No homologation-client or production-emission route
  exists here: any future programmatic emission needs a new ADR superseding
  ADR-144, an independent verifier, and explicit per-operation human
  authorization (ADR-144 §2/§5).
- **No values outside `~/finances`.** Never print, persist, or echo PII, CUIT,
  amounts, client names, CAE, credentials, or certificate material in git,
  chat, logs, scratch files, or repo artifacts. Chat and this worktree are
  outside the vault; report `READY`, `PENDING`, or `BLOCKED` plus a pointer.
- **Never interpret law, issue a legal verdict, or sign.** Name the canonical
  Spanish term from `~/finances/vocabulary.md` and cite the norm date; when the
  date is unknown, say so and route to the human. No silent redefinition.
- **Never publish to ntfy without a separate authorization.** A due-check or a
  reminder produces text for a human, never a publish call and no new topic.
- **Never read secrets.** No SOPS-encrypted manifests, `.sops.yaml`,
  `.teller.yaml`, credential stores, keyfiles, live `Secret` data, or ARCA
  token/sign/certificate bytes. Names and roles only.
- **Pointers, not doctrine.** The finances files listed under References are
  read-only owners. Do not copy their rules, lists, or dates into this skill,
  chat, or another repo file; quote at most the canonical term.
- **No new topics, no live cluster.** Do not create lanes, aliases, manifests,
  ntfy topics, or skill stubs, and do not issue cluster/Flux/Cilium calls from
  this router.
- **Route, do not replace.** Even when an owner is a command, the human keeps
  emission, CAE capture, classification, payment, and signature authority.

## Decision Gates / Dispatch Table

One row per request shape. "Owner" is what to load or invoke; "Boundary" is
what this router and that owner must not do.

| Request | Owner | Boundary |
|---|---|---|
| Company data intake | `~/finances/intake/company-data.schema.json` + `scripts/accountant-ledger.sh` | Human owns classification and loads values into the vault. No values in git or chat; the repo holds schema and role names only. Reuse the existing ledger command; do not create a second writer. |
| Cobro USD, cuenta receptora, Wallbit, Takenos, ACH/wire/SWIFT/crypto | `~/finances/vocabulary-payment-rails.md` + intake schema fields `collection_provider` / `payment_rail` | Canonical term is **cuenta receptora en dólares / USD receiving account**; rails are transport, not the account. «0%» means deposit only, with withdrawal/FX caveats. No credentials, routing numbers or statements leave the vault; the 20-business-day acreditación control stays with the human. |
| Category, tope, **Recategorización**, **IIBB**, **VEP** question | `scripts/accountant-calc.sh` | Output is `CANDIDATE_ONLY`, never a legal verdict. Cite the canonical term and the norm date; ambiguity or missing date goes back to the human. |
| **Factura E**, **CAE**, borrador, emission guidance | `.agents/skills/economia-contador/SKILL.md` + `scripts/factura-e.sh` draft | Self-service `CANDIDATE_ONLY` prep, no contador gate for routine drafts. Agent prepares and validates; the human issues in **Comprobantes en línea** and captures the CAE. Stop before submission; no `FEXAuthorize`, no homologation call, no token/certificate handling. |
| Archive PDF + CAE | `scripts/factura-e.sh` archive | Only after the human explicitly states the emission was completed. Vault stays outside git; the repo sees completion status only. Canonical naming and index row come from the owner, not from this router. |
| Deadlines, reminders, due dates | `scripts/accountant-due-check.sh` | Report-only: state and exit status. No ntfy publish, no new topic, no live cluster access; hand the text to the human. |
| Homologación, WSFEX, `FEXAuthorize`, certificado/clave ARCA | none — blocked by ADR-144 §2/§5 | No route to an emission client. Report `BLOCKED`; a future path requires a new ADR superseding ADR-144, an independent verifier, and per-operation human authorization. Never read credential bytes. |
| Any of the seven licensed acts in `~/finances/non-delegable-duties-licensed-accountant.md` §2 (items 1–7), legal classification (`régimen`, falso monotributista, RI/sociedad planning), complex IIBB, or defence/signature | Licensed accountant / CPA (**Contador matriculado**, **Firma con matrícula**) + human | Escalate (ADR-144 §4). The agent prepares questions and a document checklist only; no interpretation, no signature, no representation before the fisco. |
| Any of the six ROI triggers in `~/finances/contador-pago-roi-triggers.md` (T1–T6) | Human decision; licensed accountant when the trigger also matches the licensed-act row | Report trigger presence from the dated owner, never decide hiring, fees, or legal necessity. |
| **Clave fiscal**, pagos, altas/bajas, trámites | Human at the official portal | Agent reports state and drafts steps. No credentials, no delegated session, no click-through submit on the human's behalf. |

If two rows apply, read both and keep the stricter boundary; a licensed act, a
Clave fiscal step, or the WSFEX block always outranks a calculation candidate.

## Execution Steps

1. Classify the request against the table. One row is normal; two rows are
   allowed only when both are named. Anything else is "no route".
2. Load the named owner(s). For `~/finances` pointers, read only those files;
   do not scan the vault or copy its content into the repo or chat.
3. Apply Hard Rules before any command: values stay in `~/finances`, no secret
   reads, no publish, no cluster calls. If the task needs a real value, ask the
   human to place it in the vault and return only a status.
4. For the calculation row, label every result `CANDIDATE_ONLY` with the
   canonical term and norm date attached; do not promote it to a verdict.
5. For Factura E the agent only prepares and validates the draft self-service.
   The human issues the comprobante in **Comprobantes en línea** and captures
   the CAE; the agent archives PDF + CAE only after that explicit human
   confirmation. No submit, no signature, no filing, no homologation call and
   no production WSFEX path.
6. For licensed acts, legal classification, and ROI triggers, draft the
   questions for the licensed accountant or the human; do not answer them
   yourself. A homologation/WSFEX request returns `BLOCKED` with the ADR-144
   supersession requirement, never a command.
7. Emit the Output Contract. No values, no verdicts, no copied doctrine.

## Output Contract

Return a compact status record:

```text
route: <dispatch row or "no route">
owner: <exact owner path, command, or "human / licensed accountant">
state: READY | PENDING | BLOCKED
gate: SELF_SERVICE_CANDIDATE_ONLY | CONTADOR_ESCALATION | N/A
label: CANDIDATE_ONLY | N/A
pointer: <path in ~/finances or repo; no values>
questions: <for human or licensed accountant; empty if none>
next_action: <named human or owner action>
```

`route`, `owner`, `state`, `gate`, and `next_action` are mandatory. Never add
amounts, identifiers, client names, CAE values, credential values, or a legal
conclusion to this record.

## References

- `docs/adr/143-factura-e-emission-channel.md` — historical assisted-PC emission mechanics and credential custody; its gated programmatic phase is not an agent path.
- `docs/adr/144-factura-e-self-service-gate.md` — current gate: self-service `CANDIDATE_ONLY` prep, human emission and CAE capture, contador escalation, WSFEX disabled.
- `~/finances/vocabulary.md` — canonical Spanish terms and norm-date rule.
- `~/finances/vocabulary-payment-rails.md` — objective terminology for the USD receiving account, Wallbit/Takenos and the account-vs-rail distinction.
- `~/finances/non-delegable-duties-licensed-accountant.md` — the seven licensed acts (§2).
- `~/finances/contador-pago-roi-triggers.md` — the six ROI triggers (T1–T6).
- `~/finances/intake/company-data.schema.json` — intake contract; no values live here in the repo.
- `.agents/skills/economia-contador/SKILL.md` — domain skill for Factura E drafts, human emission and CAE archive; it does not route.
- `scripts/accountant-calc.sh` — `CANDIDATE_ONLY` calculation owner.
- `scripts/accountant-ledger.sh` — private ledger writer for intake.
- `scripts/accountant-due-check.sh` — report-only due dates.
- `scripts/factura-e.sh` — draft validation and PDF/CAE archive commands.
