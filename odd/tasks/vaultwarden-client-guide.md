Status: Active
Lane: docs/vaultwarden-client-guide (worktree ~/workspaces/homelab.docs-vaultwarden-client-guide)
Base: forgejo/main @ 55cb63177
Risk: item 3 (the human guide's "one fill path / no bulk import / KeePassXC is the human vault" contract is consumed by operators)

## Specs

S1. User request, verbatim:
> no me sale nada decir y esto la verdad que es relevante porque es una ui de la bitwarden password manager extension y no entiendo por qué es más óptimo que el key pass exe extension browser que anteriormente estaba usando bitwarden es un protocolo y o una app muy usada y muy recomendada por users linux seniors enfocados en privacidad seguridad y anonimidad etc y boldwarden es un Rust based excelente engine pero necesito un human guide explanation documentado para clarificar las diferencias funcionales y de valor a largo plazo y management y seguridad de pass y extension browser versus boltwarden deployment subhost plus bitwarden extension browser integration y como hay muchos ui buttons mucha configuración en ui me gustaría que feches de vuelta la docs y crees la más poderosa posible config as code posible es decir no se puede configurar todo lo de la bitwarden password manager ui extension browser through code and or through api calls ya que sería lo mejor incluso deberíamos subir un iss a github si eso no es posible porque tengo que hacer ui clicking obligatoriamente no tiene sentido

S2. Deliverable A — a human guide (docs/guides/) explaining, with evidence, the functional and long-term value differences between: KeePassXC-Browser + KeePassXC local DB; Bitwarden browser extension + self-hosted Vaultwarden with Authelia OIDC (ADR-134/140/142); and what neither solves (master password / zero-knowledge, backup drill pending). It must not become a marketing page: state trade-offs honestly, keep KeePassXC as the human vault and prohibit bulk import/cutover per the current guide.

S3. Deliverable B — evidence table: which parts of the Bitwarden browser-extension UI/settings can be configured as code (browser managed policies, `bw` CLI, API, vault-stored organization policies) and which cannot. Cite official Bitwarden docs/source. Distinguish server-side config (already GitOps in this repo) from client-side extension state (per-browser profile).

S4. Deliverable C — if a meaningful part of the extension UI cannot be configured as code, file ONE upstream GitHub issue in the Bitwarden clients repo (canonical upstream) with a minimal reproducible ask and links to docs. Do not invent a capability or claim an API exists. Forgejo remains canonical for this repo; the issue is upstream-only.

S5. Constraints: no secret values or password payloads in docs/issues; use the cognitive-doc-design skill for the guide; use the issue-creation/gh-issues skill for the upstream issue; docs-only slice (no live cluster mutations); link the new guide from docs/guides/README.md with an atomic row.

## Tasks

T1 [S1-S3] Research config-as-code surface of the browser extension + fetch official docs; return cited evidence — explorer — pending.
T2 [S1,S2,S5] Write the human comparison/decision guide and README row — worker — pending.
T3 [S3,S4,S5] Write the evidence table into the guide and, if justified, file the upstream GitHub issue — parent — pending.
T4 [S1-S5] Verify (doc links, vocabulary, ADR if needed), work-unit commits, push, PR — parent — pending.

## Log

L1. 2026-11-23 — user request, verbatim (see S1). The operator wants a documented human explanation of KeePassXC-Browser vs Bitwarden extension + self-hosted Vaultwarden, and wants client UI configuration possible as code; if not possible, an upstream GitHub issue.

L2. 2026-11-23 — lane opened with `wt switch --create docs/vaultwarden-client-guide --base forgejo/main` from `55cb63177`.

L3. 2026-11-23 — T1 research: managed config covers only `environment.*` in `apps/browser/src/managed_schema.json` (server URL at install, with browser/version caveats); `bw` CLI and Public/Vault Management APIs configure CLI/server state only; no documented endpoint writes extension-local settings; Vaultwarden implements only a subset of Bitwarden org policies and lacks require-SSO/vault-timeout/remove-export. Remaining mandatory UI steps: SSO identifier entry, login/unlock, timeout/autofill choices, native-password-manager opt-out and reset-to-preconfigured for already-installed extensions. Sources: Bitwarden self-host client docs, managed_schema.json, CLI/API docs, Vaultwarden wiki/source.

L4. 2026-11-23 — T3 upstream issue: operator authorized publishing. `bitwarden/clients` browser form explicitly redirects feature requests to Community Forums, but no forum credential is available, so the draft was published with the agent C1a credential as https://github.com/bitwarden/clients/issues/24987 (author aner-dev, state OPEN) and verified by `gh issue view` readback. Top duplicate hits (#2160, #989, #20303, #23860, #19467, #14600) are pasted in the body; none asks for a managed SSO identifier. A forum-ready shorter post is staged at /tmp/bitwarden-forum-post.md for the operator; nothing was posted there.

L5. 2026-11-23 — T2 guide delivered by worker and reviewed by parent: docs/guides/vaultwarden-client-decision-guide.md with one atomic README row. The worker cited managed-policy keys (`selfHostedServerUrl`, `disableAutoFill`, `disableLogout`, `disableRequestSSO`) that do NOT exist upstream; parent fetched the actual `apps/browser/src/managed_schema.json` (only `environment.{base,webVault,api,identity,icons,notifications,events}`) and corrected the table and the mandatory-UI-steps wording. The upstream issue link was added to the guide. Scoped `check-doc-links.sh` PASS 0 findings, `check-vocabulary.sh` PASS 0 NEW, `git diff --check` clean. Full doc-link gate remains red on unrelated pre-existing files.

L6. 2026-11-23 — published: merged main tip `0f5f0e3ba` (unrelated x402 changes, no conflict), base-integrity PASS, pushed `docs/vaultwarden-client-guide` to `forgejo` and opened PR #858 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/858), label type:docs. Merge remains the operator's decision.
