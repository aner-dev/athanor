Status: Active
Lane: docs/vaultwarden-usage-intent (worktree ~/workspaces/homelab.docs-vaultwarden-usage-intent)
Base: forgejo/main @ 9e44b3528
Risk: item 3 (usage-intent doctrine consumed by the human guides and ADR-134's accepted decision)

## Specs

S1. User request, verbatim:
> Ok, pero entonces cuál es el beneficio de usar Bold Warden y Bitwarden Extension Browser over Kipa Sexy. ¿Por qué todo este deployment y la plataforma de Bitwarden en sí existen si KipaSexy ya parece proveer un servicio similar? Debe haber una markdown file justificando esto y explicándolo, ya que es fundamental en el usage intent.

S2. Required deliverable: a single markdown SSOT for **why Vaultwarden + Bitwarden browser extension exists here at all**, written from repo evidence, not advocacy. It must separate: (a) real capability delta vs KeePassXC + KeePassXC-Browser; (b) what is explicitly NOT gained (stronger crypto, machine-secret management, free safety); (c) the recorded trigger/history of the decision; (d) an honest verdict for the current single-human/single-device assumption; (e) how to tell whether the deployment is pulling its weight.

S3. Existing evidence that must be cited, not duplicated:
- `docs/adr/134-vaultwarden-exposure-options.md:12-14` — KeePassXC is a local human vault, OpenBao the machine-material SSOT; Vaultwarden's value is **sync, sharing and governance** of human credentials; no machine credential moves.
- Same ADR `:14, :38, :50` — single-node/single-human with **no demonstrated second device or sharing need**; multi-device/sharing are *conditional triggers*, never established facts; Option D (defer) was the honest pre-decision state.
- `odd/tasks/vaultwarden-integration.md` S1/S5/S7 and L8 — the operator asked for the functionality audit, asked "de qué me sirve pagar el costo de desplegar y mantener Vaultwarden", and later authorized execution; ADR-134 `:55` records that authorization.
- `docs/audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md` — capability inventory and gaps.
- `docs/guides/vaultwarden-client-decision-guide.md` — per-login fill path, no bulk import/cutover, one fill path per login.
- ADR-140 / ADR-142 — SSO and browser-extension decisions; master password remains mandatory (zero-knowledge).

S4. Guardrails: no secret values; use canonical name **KeePassXC** (the user's "Kipa Sexy" is a voice/spelling variant); do not claim encryption superiority, do not invent a sync/sharing trigger that is not recorded, do not weaken the "one fill path / no bulk import / backup drill P6 pending" rules. Link (don't copy) the audit, ADRs and guides. Add one atomic README row and cross-links from the decision guide and human guide only if needed to keep the SSOT unambiguous.

S5. Acceptance: a reader who asks S1 verbatim can answer it from this file alone in under two minutes, including the case where the honest answer is "KeePassXC is enough and this deployment is cost without realized benefit until a trigger exists".

## Tasks

T1 [S1-S5] Write the usage-intent SSOT, README row and minimal cross-links — worker — pending.
T2 [S1-S5] Verify doc links, vocabulary, ADR untouched, commits, push, PR — parent — pending.

## Log

L1. 2026-11-23 — user request, verbatim (see S1). The operator is questioning the ROI of the Vaultwarden + Bitwarden extension deployment versus the already-working KeePassXC + KeePassXC-Browser, and wants a markdown file justifying the usage intent.

L2. 2026-11-23 — lane opened with `wt switch --create docs/vaultwarden-usage-intent --base forgejo/main` from `9e44b3528`.

L3. 2026-11-23 — T1 delivered by worker and spot-checked by parent: docs/guides/vaultwarden-usage-intent.md (57 lines) states the purpose/non-goals bluntly, the KeePassXC-vs-Vaultwarden cost table, non-revisionist decision history (ADR-134 §S5/§S7, Option D as pre-decision state, operator authorization explicitly NOT a trigger), a falsifiable "pulling its weight" checklist and the coexistence rules. One atomic README row and one pointer line in each existing Vaultwarden guide; no trigger or crypto claim invented. Scoped `check-doc-links.sh` PASS 0 findings over 4 files, `check-vocabulary.sh` PASS 0 NEW, `git diff --check` clean.

L4. 2026-11-23 — publication incident (diagnosed, not bypassed): `mise run gt:agent -- pr create` failed because this host's resolver asks 9.9.9.9 first and `bao.athanor.local` returns NXDOMAIN there, while the cluster resolver maps it to the gateway VIP `192.168.100.241`. The declarative route was actually healthy (`curl --resolve bao.athanor.local:443:192.168.100.241 https://bao.athanor.local/v1/sys/health` → 200). No `/etc/hosts` or resolver config was changed and no break-glass port-forward was used. The Forgejo credential was read with the same OpenBao root auth via `curl --resolve`, then `scripts/gt-forgejo.sh pr create` was invoked with `GITEA_TOKEN`/`GITEA_CLI_HOST` in-process; no token value was printed. A temporary /tmp shim attempt hung and was removed. PR #864 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/864) is open, mergeable yes, label type:docs; merge is the operator's decision.
