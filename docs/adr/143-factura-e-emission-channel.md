# ADR-143: Factura E Emission Channel — Assisted PC First, Gated WSFEX

## Status

**Superseded by:** ADR-144 (Factura E Self-Service Gate — Candidate-Only Agent, Human Emission, Accountant Escalation)

- **Date:** 2026-11-22
- **Deciders:** Aner
- **Technical Domain:** Conventions (personal document workflow), Agent Harness, Security (host credentials)

## Context

The operator needs a reliable way to issue a Factura E for foreign-customer work while still learning the monotributista workflow. The preferred interaction is a keyboard-driven flow on the PC with agent guidance, not the mobile app. Formal emission matters: a Factura E is an irreversible fiscal act, and the contador has not yet closed the régimen, point-of-sale, currency and payment-date questions (ODD task T1).

Primary-source evidence frozen in `odd/factura-e-emission-assist/handoff/t0-evidence.md` (checked 2026-11-22) establishes:

- ARCA publishes `wsfexv1` (Factura Electrónica de Exportación V1, RG 2758/4401) as a SOAP/HTTPS web service with developer manual V3.1.1. `FEXAuthorize` returns the CAE; requests carry `Auth(Token, Sign, Cuit)`.
- `Cbte_Tipo=19` is Factura de Exportación E, `Tipo_expo=2` is servicios, `Fecha_pago` is mandatory for 19+2/4, and the point of sale must be enabled as FEEWS (`FEXGetPARAM_PtoVenta`).
- WSAA issues Token + Sign from a CMS-signed request using an ARCA-issued X.509 certificate tied to the fiscal key.
- The official channels for export of services are "Comprobantes en línea" and "Webservices"; the Facturador/mobile app covers tickets and notas C up to $500.000 per operation, not Factura E.
- No public REST/JSON emission API and no official agentic/MCP integration was found. The SOAP contract is therefore the only programmatic route, and it has to be treated as an external, changeable dependency.

ADR-128 fixes the durable document store as folder + toolkit-CLI under `<vault>/facturas/YYYY-MM/` with a canonical name, `index.csv` and `sha256`. That decision stays as it is: this record decides *how the CAE is obtained*, not where the resulting PDF lives. ADR-111 fixes the host-credential pattern: one authorized vault unlock, credentials read into one process environment, never into git or the worktree.

## Decision

Adopt a two-phase emission channel. Nothing emits before the T1 contador gate closes, and no phase allows autonomous production submission by the agent.

### Phase 1 — Assisted PC channel (default now)

1. The human issues the Factura E in ARCA **Comprobantes en línea** from the PC using the fiscal key. The final authorization is a human act; the agent does not submit a fiscal document on its own.
2. The agent prepares and validates a draft from contador-approved fields, guides the browser flow step by step, and captures the CAE only after the human has issued the comprobante.
3. The agent archives the PDF + CAE with the ADR-128 convention (`<vault>/facturas/YYYY-MM/`, canonical name, `index.csv` row, `sha256sum`, whole-folder mirror), following the human guide delivered by PR #793 for the vault workflow.
4. This phase uses no certificate, no WSAA, no `FEXAuthorize`, and no agent handling of the fiscal key. The Facturador/mobile app is rejected as a Factura E channel: its documented scope is tickets and notas C under the $500.000 limit.

### Phase 2 — Programmatic WSFEX (gated)

1. Use `wsfexv1` SOAP with `FEXAuthorize` and `Auth(Token, Sign, Cuit)`. The header uses `Cbte_Tipo=19`, `Tipo_expo=2` and a mandatory `Fecha_pago`; the point of sale must be the FEEWS type confirmed through `FEXGetPARAM_PtoVenta`. WSAA Token + Sign come from the ARCA-issued certificate and are passed to `Auth(Token, Sign, Cuit)`.
2. Validate first against homologation `https://wswhomo.afip.gov.ar/wsfexv1/service.asmx` with synthetic fixtures and negative tests. Production `https://servicios1.afip.gov.ar/wsfexv1/service.asmx` is called only after the ADR is Accepted, the contador's OK is recorded, and an explicit human token authorizes that specific emission. No test or CI job calls either endpoint.
3. The production gate keeps one real emission, an audit log without PII, and a documented Nota de Crédito E rollback path. Phase 2 does not replace Phase 1: the assisted channel remains the default until the gate is cleared.
4. No REST/JSON or agentic API is assumed to exist; neither was found in the primary sources.

### Credential custody (decided here, not deferred)

The OpenBao **host plane** is the machine SSOT for the ARCA certificate and private key, under the same discipline as `mise run gh:agent`, `mise run gt:agent` and `mise run podman:login` (ADR-111):

1. The ARCA certificate and private key live outside git in the host-plane KVv2 record planned at `secret/data/host/arca/wsfex` (properties `certificate_pem` and `private_key_pem`). The record is an implementation follow-up; this ADR creates no record and no task, and no code lands before this ADR is Accepted.
2. A scoped task (planned name `arca:wsfex`) materializes the material into the environment of one process only, under one authorized unlock. Values arrive on stdin, never in argv, logs, chat or the worktree. WSAA Token/Sign stay in memory for their 12-hour validity and are refreshed in-process; they are never written to the vault, a file or git.
3. KeePassXC remains the human gate for the OpenBao root token — the one allowed pop-up — but **KeePassXC-only is not the primary machine path**: it is an interactive human unlock with no scoped per-process injection, so every WSAA refresh would become pop-up ceremony and would leave the SOAP client without a repeatable interface. It is not a credential store for an automated client here. The operator already holds the ARCA private key in KeePassXC; that entry is the human seed source for the one-time OpenBao record, never a runtime store for the SOAP client.
4. **No credential belongs in git**: a repository mirror, clone or backup would copy the private key into durable, broadly readable history, and rotation would require rewriting that history. The ADR-128 vault stores emitted documents, not live credentials; the two stores stay separate.
5. Rotation and revocation are documented follow-ups: seed with `mise run host:seed` under the authorized unlock with values on stdin; any overwrite of a present property is a rotation requiring `--rotate` plus the recorded acknowledgement (ADR-111 D5). On certificate expiry or suspected exposure, rotate the OpenBao record and revoke/reissue at ARCA; audit lines name the record and a fingerprint, never the value. Exact task wiring and the live record are created only after acceptance, in the implementation slice.

## Consequences

### Positive

- Keyboard-driven emission: the human keeps the fiscal act and the PC flow, while the agent removes the mobile friction.
- Repeatable, validated draft: field checks (`19`, `2`, FEEWS, mandatory `Fecha_pago`, currency quote) happen before a human ever opens the ARCA form.
- Archived CAE: PDF and CAE land in the ADR-128 folder/index with a checksum, so fiscal evidence is searchable and backup-ready.
- One machine credential home: the certificate is never in git, and agent consumption follows the established scoped-process pattern instead of inventing a new one.

### Negative / Trade-offs

- SOAP complexity: WSFEX and WSAA need XML/CMS handling, parameter lookups and homologation fixtures; this is materially more work than the assisted flow.
- Certificate lifecycle: the ARCA certificate and private key need expiry tracking, rotation and revocation at two places (OpenBao and ARCA).
- Irreversible fiscal act: a wrong emission cannot simply be deleted; correction runs through a Nota de Crédito E.
- Contador dependency: régimen, FEEWS alta, MiPyME status, client-country `ID_impositivo`, currency quote and `Fecha_pago` must be confirmed before anything is issued.
- No official agentic API: guidance and drafting are local conveniences; there is no supported agent-to-ARCA integration to rely on.

### Risks — independent verifier required before production

- **Risk 1 — irreversible emission:** a production `FEXAuthorize` creates a fiscal document with real legal and accounting effects. The independent verifier must confirm the contador gate, the explicit human token, the draft field checks and the documented Nota de Crédito E rollback path before any production call.
- **Risk 2 — credentials/certificate:** the ARCA private key can sign WSAA requests. The independent verifier must confirm before production that the material exists only in the OpenBao host plane, enters one process environment, leaves no copy in git/chat/worktree, stays in memory as Token/Sign, and has a working rotation/revocation runbook.
- **Risk 3 — external ARCA contract:** endpoints, manual field rules and WSAA behaviour are controlled by ARCA and can change without this repository changing. The independent verifier must confirm before production that homologation evidence is current, live endpoints are not touched by tests, and the implementation matches the cited manual version; drift reopens this ADR rather than being patched silently.

## Related ADRs

- **ADR-128** (Personal Document Management: Folder + Toolkit-CLI, DMS Deferred) — supplies the archive convention for PDF + CAE. This ADR adds an emission channel and does not reverse the folder + toolkit-CLI decision or the deferred DMS pilot.
- **ADR-111** ([Host Credential Provisioning Under One Authorized Unlock](111-host-credential-provisioning-under-one-unlock.md)) — supplies the host-plane custody and scoped-process pattern adopted for the ARCA certificate and private key.

## References

- ARCA webservices index: https://www.arca.gob.ar/ws/documentacion/ws-factura-electronica.asp
- WSFEX developer manual V3.1.1: https://www.arca.gob.ar/ws/documentacion/manuales/WSFEX-Manualparaeldesarrollador_V3.1.1_ARCA.pdf
- WSAA documentation: https://www.arca.gob.ar/ws/documentacion/wsaa.asp
- Official export-of-services channels: https://www.arca.gob.ar/fe/emision-autorizacion/exportacion-servicios.asp
- Facturador scope: https://www.arca.gob.ar/facturador/
- Catalog of SOAP webservices: https://www.arca.gob.ar/fe/ayuda/webservice.asp
- Local evidence pack: `odd/factura-e-emission-assist/handoff/t0-evidence.md`
- Vault workflow guide: PR #793 (human guide for personal document management); not merged into this base yet, so T5 reuses it instead of duplicating it
