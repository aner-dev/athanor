---
name: secret-contract-proposal
description: >
  Trigger: secrets/contract.yaml needs a new entry, atuin/velero/backup
  keys missing from contract, bao:converge follow-up, ExternalSecret
  references a secret with no contract entry. The contract file is
  blocked for agent reads (read tool) and edits by harness safety, so
  the agent NEVER writes it directly — instead it delivers a structured
  proposal block (file, anchor lines, exact YAML, why) the human applies.
  WHAT lives in docs/conventions/external-secrets-contract.md (ADR-088).
license: Apache-2.0
---

# Secret Contract Proposal

Scope: homelab repo only. This skill produces a human-applied edit plan
for `secrets/contract.yaml` (SecretPayloadContract, ADR-088). The file
holds shape only (paths, names, generators) — never MATERIAL — but the
harness blocks agent access, so all changes go through the proposal
template below. No push/PR/merge without an explicit order.

## Why the file is agent-blocked

Gentle safety policy denies the `read`/`edit` tools on `secrets/contract.yaml`
(and live `Secret` data). The project declares the contract FORMA
(`docs/conventions/external-secrets-contract.md`), but the harness filter
wins: never attempt to bypass it with `read`, and never `edit`/`write` the
contract. Inspect structure only via `grep`/`sed` line ranges (names and
generators, never values — the file contains none).

## Procedure

1. **Locate the mold.** `grep -n "secretName: <nearest-app>-backup"` (or the
   closest same-`responsibility` entry). Read its full stanza via
   `sed -n '<start>,<end>p'` — typically 15–20 lines covering
   `namespace`, `path`, `responsibility`, `target.secretName`,
   `target.keys`, `properties[]`, `consumers[]`, `notes`.
2. **Check for drift first.** `grep -n "namespace: <app>\|path: k8s/<app>/"`
   — if the app already has entries, the new payload may extend one
   instead of opening a section. If the ExternalSecret exists with no
   contract entry, say so: that is itself drift.
3. **Pick the generator from the closed vocabulary** (never invent one):
   | Generator | Meaning | rotationClass / rotationOwner |
   |---|---|---|
   | `external:<VAR>` | Provider-minted outside OpenBao (RustFS, desec, Cloudflare) | `external` / provider name (`rustfs`, `desec`, `cloudflare`) |
   | `random:b64-32`, `random:hex32` | Generated at converge | per entry |
   | `preserve` | Live value kept as-is, never generated/rotated | `none` / `none` |
   | `human-ceremony` | Issued in a logged ceremony | per entry |
   | `adopt:<old>` | ADR-095 alias copy, server-side, no value handling | `external` / provider |
   Unsure which applies → `preserve` (non-destructive) + flag the
   operator to confirm. Bucket-scoped RustFS S3 keys always mirror the
   `forgejo-backup` mold (`external:<APP>_S3_*`, owner `rustfs`).
4. **Find the anchor.** Sections are alphabetical by app
   (`# --- <app> ---` banners). New first-app → insert before the
   current first section; new last-app → append after the file's final
   `notes:` line. Report exact line numbers from `grep -n` + `wc -l`.
5. **Emit the proposal** using the template below — file, anchor (quote
   2–3 lines above/below), exact YAML, why (consuming manifest path:line,
   ESO `secretKey` names it must match, ADR-088 rule), and apply steps.
6. **Apply steps (human):** insert block → `mise run bao:converge`
   (+ `--adopt-alias old=new` when using `adopt:`) → verify ESO sync
   (`kubectl get externalsecret -n <ns>`) → verify consumer (CNPG backup,
   Velero BSL, chart secretRef). Never paste secret values into chat;
   the proposal carries names only.

## Proposal template (copy, fill, hand to human)

```markdown
### Contract proposal: <app> / <secretName>

File: `secrets/contract.yaml`
Anchor: <BEFORE line N `...` / AFTER line M `...`> (action: insert
before L26 | append after L432 | extend section `<app>` at Lx)

\`\`\`yaml
    # --- <app> ------------------------------------------------------------
    - namespace: <ns>
      path: k8s/<ns>/<record>
      responsibility: backup
      target:
        secretName: <secret>
        keys:
          <property>: <SECRET_KEY>
      properties:
        - name: <property>
          generator: <vocabulary value>
          rotationClass: <class>
          rotationOwner: <owner>
      consumers:
        - <Kind> <name> (<usage>)
      notes: <origin + rotation procedure>
\`\`\`

Why: <manifest path:line> references secret `<secret>` keys
`<SECRET_KEY>` via ExternalSecret `<es-name>` (refs only); contract has
<no entry for <app> / entry lacks <property>> → ESO sync + converge
have no declared payload (ADR-088 violation).
Mold: `<nearest-app>-backup` (contract.yaml:<lines>).
Generator rationale: <why this generator, or what operator must confirm>.
Apply: insert → `mise run bao:converge` → verify ESO + consumer.
Risk: none (names only, no MATERIAL) | item 1 if generator choice
forces a rotation (adopts/externals need provider-side action first).
```

## References

- Norm: `docs/conventions/external-secrets-contract.md` (ADR-088)
- Generator aliasing: ADR-095 (`adopt:<old>`, server-side copy)
- Rotation lane: `mise run bao:converge` (+ skill `bao-operator` for
  live reads — token rules apply, MATERIAL never printed)
